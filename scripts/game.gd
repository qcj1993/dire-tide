extends Node2D
## 战场世界（v0.2：地面 + 光照 + 单位 + 基础交战）
##
## 视觉上的四条底线（这版就是为了把"平贴图"撑出空间感）：
##   1) 底噪地面 + 暗场环境光 + 局部暖光
##   2) 单位必须有软投影（站住），不能"贴"在地上
##   3) y_sort 深度排序（前后遮挡成立）
##   4) 三半径碰撞（受击 / 推挤 / 选中环）与贴图轮廓对齐
##
## 场景全代码搭，只有 main.tscn 一个节点挂本脚本。

const WORLD := Vector2(2600, 1700)
## 相机在场地外还能走多远。640x720 视口在 zoom 1.28 下可视约 1000x562，
## 边距取 220 时，主角贴四边后的屏幕位置约 (332/947, 332/387)——
## 全部落在 HUD 的空白区里，既不会压在顶部血条下，也不会钻进技能键/摇杆里。
## 这个值同时决定场地外那圈延伸地面的宽度（ground_pad.gd）。
const CAM_PAD := 220.0

var ground: Sprite2D
var decor: Sprite2D
var camera: Camera2D
var ambient: CanvasModulate
var _vat_lamps: Array[PointLight2D] = []
var _vat_glows: Array[Sprite2D] = []
var _hero_light: PointLight2D
var _boss_light: PointLight2D
var _candles: Node2D          # 烛火层：Boss 阶段/重击时调用 flare() 做全场明暗呼应
var _boss_aura: BossAura = null  # Boss 阶段气场：二阶段琥珀雾 / 狂暴赤红雾 + 余烬（常驻可读）
var _grade_mat: ShaderMaterial  # 全屏后期：暗角对齐安全区，刘海横屏不把可用画面压偏
var _grade_safe_uv := Vector4(-1, -1, -1, -1)
var _light_t := 0.0
var _boss_light_base := 0.40
var _boss_light_col := Color(1.0, 0.52, 0.26)
var rng := RandomNumberGenerator.new()

var entities: Node2D
var hero: Unit
var boss: Unit
var creeps: Array[Unit] = []

var _proj: GDScript = null
var _atk_cd := 0.0
var _hits := 0
var _shots := 0                 # 已发射的普攻弹道数（验收用）
var _last_shot_kind := ""       # 最近一次弹道 kind（验收用）

# ---- 触屏 / 技能 ----
var hud: Hud
var boss_ai: BossAI
var arena: Arena
var _joy := Vector2.ZERO
var _hero_vel := Vector2.ZERO     # 主角当前速度（带惯性），不直接用摇杆值
var _cd := {"nova": 0.0, "shield": 0.0, "stone": 0.0}
var _shield_t := 0.0
var _invuln := 0.0
var _wave_t := 3.0
var _dead_t := 0.0
var _shake := 0.0
var _vat_demo := -1.0       # >=0 时进入存糖演示（值=初始液面），仅截图用
var _corner := ""           # --corner=tl/tr/bl/br：把主角按到世界四角，验收边缘可读性
var _auto := false          # --auto：无人值守连放技能，给截图验收用
var _auto_t := 0.0
var _auto_i := 0
var _walk := false
var _auto_clock := 0.0
# ---- 夜宴循环：杀怪掉糖 → 走到糖罐存糖 → 罐满开席 ----
var _candy := 0
var _vat_fill := 0.0
var _vats: Array[Node2D] = []
var _dep_t := 0.0
var _won := false
const VAT_RANGE := 132.0     # 存糖的作用半径

# ---- 局内进度 ----
# 胜负必须有"代价"：只有罐子满算赢、糖心用光算输，那一颗糖的取舍才成立。
var _elapsed := 0.0
var _kills := 0
var _revives := Balance.REVIVES
var _tier := 1
var _result := 0             # 0=进行中 1=夜间开席（胜） 2=糖心耗尽（负）

# ---- 装备 ----
# 装备不是"面板上的数字"，是"角色身上多出来的东西"：
# 每一件都在 GearFx 里有对应的常驻表现，弹道/命中/攻速都跟着变。
var _owned: Array[String] = []
var _stats := {"ms": 0.0, "as": 0.0, "atk": 0.0, "hp": 0.0, "regen": 0.0, "range": 0.0}
var _gear_fx: GearFx
var _shop_demo := false
var _die_demo := -1.0        # >0 时倒计时，到点把主角打死（截图验倒地用）
var _rage_demo := false
var _win_demo := -1.0
var _lose_demo := -1.0
var _elite_demo := false
var _spit_demo := false
var _combo_demo := false          # 连携验收：定时放 nova→stone，展示挂霜与脆裂
var _combo_t := 0.0
var _shield_demo := false         # --shield：定时起盾，专查球壳有没有糊住主角
var _shield_t0 := 0.0
var _restart_demo := -1.0
var hero_id := "sugar"            # 当前英雄（Balance.HEROES 的 key）
var _in_menu := false            # 开局选人界面开着：局内时间/刷怪/输入全停
var _menu_want := false          # --menu：强制先显示选人界面（截图/验收）
var _hero_arg := ""              # --hero=<id>：直接指定英雄
var _codex_want := false         # --codex：打开招式说明（配合 --menu / --pause）
var _heroprobe_demo := false     # --heroprobe：选人/图鉴几何与切换断言
var _atkprobe_demo := false      # --atkprobe：三英雄普攻动作/弹道/命中断言
var _atkdemo := false            # --atkdemo：定时普攻截图演示（配合 --hero= 与 --cap）
var _fxprobe_demo := false       # --fxprobe：高波次同屏特效预算/回收/清场压力断言
var _p2probe_demo := false       # --p2probe：Boss 二阶段气场 / 冲锋残影 / 狂暴 / 击杀渐隐断言
var _p2demo := false             # --p2demo：一阶段→二阶段→狂暴 气场与残影定时截图演示
var _atk_demo_t := 0.0
var _atk_demo_next := 0.45
var _atk_dummy: Unit = null      # 演示/验收用固定靶（不进 creeps）

# ---- 新手引导 ----
# 0=还没开始 1=已提示移动 2=已提示击杀 3=已提示存糖 4=已提示商店 5=结束
var _hint_stage := 0
var _arrow: Node2D
var _hitstop_until := 0          # 绝对毫秒；0 = 没在顿帧
var _hitstops := 0               # 验收计数：确认顿帧真的触发过

# ---- 应用生命周期：切后台自动暂停 ----
# 手游场景里接个电话、切出去回个消息是家常便饭。不暂停的话，
# 回来时糖心已经掉光、计时和刷怪全乱了——玩家只会觉得"这游戏有 bug"。
var _bg_suspended := false
var _user_paused := false        # 玩家手动暂停（暂停键），与切后台的 _bg_suspended 互不覆盖
var _resume_guard := false        # 回前台第一帧丢弃后台累积的大 delta
var _lifecycle_check := false     # --lifecyclecheck：自测后台暂停 + 静音持久化
var _pause_demo := false          # --pause：自动按一次暂停再继续，验遮罩与"时间真的冻住"
var _pausehold_demo := false      # --pausehold：手指压着摇杆时切后台，回来不能自己跑
var _hitprobe_demo := false       # --hitprobe：量右上角设置键的触摸热区
var _shopprobe_demo := false      # --shopprobe：量商店卡片尺寸与命中（两列三行重做版）
var _touchprobe_demo := false     # --touchprobe：真机触屏边界（双指同键/旋转/双击重开）
var _resprobe_demo := false       # --resprobe：结算卡在 16:9/4:3/16:10/20:9/21:9/小窗 的几何断言
var _bossfx_demo := false        # --bossfx：Boss 技能特效逐招演示（仅截图验收）
var _bossfx_t := 0.0
var _bossfx_i := 0
var _tgprobe_demo := false       # --tgprobe：红场里并排对比 普通/狂暴 两档预警圈（仅截图验收）
var _tgprobe_t := 0.0
var _tgprobe_i := 0
var _bossfx_n := {"slam": 0, "charge_hit": 0, "charge_stop": 0, "trail": 0, "ghost": 0, "phase2": 0, "enrage": 0}

# ---- 通关机器人（--bot，只用于端到端验收）----
# 它会自己打怪、攒糖、回罐存糖、够了就买装备。
# 存在的意义：验证"这一局到底能不能赢、要多久赢"，
# 单靠 --auto 只能证明画面不崩，证明不了核心循环闭合。
var _bot := false
var _record := false             # 机器人局是否写存档（默认否，避免冲掉玩家战绩）
var _demo_run := false           # 验收演示局：伪造胜负，一律不写存档
var _bot_t := 0.0
var _bot_i := 0
var _bot_combo_step := 0         # 机器人连招决策计数器
var _bot_buys := 0
var _bot_gear_n := 2             # 机器人要买几件装备（--botbuy=N）


func _ready() -> void:
	rng.seed = 20261211
	Fx.reset_stats()
	DmgText.reset_stats()
	_build_ground()
	_build_decor()
	_build_banquet()
	_build_lights()
	_build_atmosphere()
	_build_entities()
	# 糖罐是搭氛围时顺手摆的，那会儿 entities 还不存在，于是它们直接挂在根节点上，
	# 永远画在所有单位之上——主角站到罐子边上会被整个罐子盖住，读起来像"钻进锅里"。
	# 补一次 reparent 进 y_sort 层，前后遮挡才由脚下 y 决定。
	for v in _vats:
		var vr: Node = v.get_parent()
		if vr != null and vr.get_parent() == self:
			vr.reparent(entities, true)
	_build_arena()
	_build_camera()
	_build_hud()
	_sync_grade_safe_area()
	if FileAccess.file_exists("res://scripts/projectile.gd"):
		_proj = load("res://scripts/projectile.gd")
	for a in OS.get_cmdline_user_args():
		if a == "--lifecyclecheck":
			_lifecycle_check = true
		elif a.begins_with("--hero="):
			var hid := a.substr(7)
			if Balance.HEROES.has(hid):
				hero_id = hid
				_hero_arg = hid
		elif a == "--menu":
			_menu_want = true
		elif a == "--codex":
			_codex_want = true
		elif a == "--heroprobe":
			# 验收用：选人界面几何 / 三英雄切换 / 图鉴 / 开始 / 暂停内图鉴
			_demo_run = true
			_heroprobe_demo = true
		elif a == "--atkprobe":
			# 验收用：三英雄普攻的动作（swing/lunge）、弹道种类与命中伤害断言
			_demo_run = true
			_atkprobe_demo = true
		elif a == "--atkdemo":
			# 验收用：静置假人 + 定时普攻，配合 --cap 截出手/飞行/命中
			_demo_run = true
			_atkdemo = true
		elif a == "--fxprobe":
			# 验收用：同屏特效预算（软线削粒/硬线跳过/优先级只缩粒/回收归零）+
			# 14 只小兵围一圈真实清场，校验峰值不越线、飘字不超上限
			_demo_run = true
			_fxprobe_demo = true
		elif a == "--p2probe":
			# 验收用：一阶段无气场无残影 → 二阶段常驻气场+冲锋 ADD 残影 → 狂暴换色 → 击杀渐隐
			_demo_run = true
			_p2probe_demo = true
		elif a == "--p2demo":
			# 验收用：Boss 同画面定时演示 一阶段冲锋 / 二阶段气场+火影 / 狂暴气场
			_demo_run = true
			_p2demo = true
		elif a == "--pause":
			# 验收用：1.6s 后按一次暂停、停 2s 再继续，截遮罩并核对局内时间冻住
			_demo_run = true
			_pause_demo = true
		elif a == "--pausehold":
			# 验收用：手指压着摇杆时切后台（系统不补 touch-up），回来角色不能自己走
			_demo_run = true
			_pausehold_demo = true
		elif a == "--hitprobe":
			# 验收用：量暂停/静音/糖铺三键的热区覆盖，并对比旧规则
			_demo_run = true
			_hitprobe_demo = true
		elif a == "--shopprobe":
			# 验收用：量商店卡片高度/触控带是否到 44pt，核对四角与缝隙命中及真实购买
			_demo_run = true
			_shopprobe_demo = true
		elif a == "--touchprobe":
			# 验收用：双指同键去重 / 旋转时清手指状态 / 双击再来一局不重复重开、不误起杆
			_demo_run = true
			_touchprobe_demo = true
		elif a == "--resprobe":
			# 验收用：结算卡随比例（长屏两栏 / 4:3 放大 / 小窗兜底）与安全区居中的几何断言
			_demo_run = true
			_resprobe_demo = true
		elif a == "--auto":
			_auto = true
		elif a == "--walk":
			_auto = true
			_walk = true
		elif a == "--bossfx":
			# 验收用：冻结 Boss AI，按固定节拍依次放砸地/冲锋命中/急停/二阶段/狂暴
			_demo_run = true
			_bossfx_demo = true
		elif a == "--tgprobe":
			# 验收用：把场面推进狂暴红光，左右并排 普通/狂暴 预警圈看对比度
			_demo_run = true
			_tgprobe_demo = true
		elif a == "--shop":
			# 验收用：开局就把糖铺摊开，截 UI 图
			_shop_demo = true
			_candy = 40
		elif a == "--die":
			# 验收用：1.2s 后把主角打死，看倒地姿势
			_die_demo = 1.2
		elif a == "--rage":
			# 验收用：开局把 Boss 压到 30% 血，直接进狂暴演出
			_rage_demo = true
		elif a.begins_with("--gear"):
			# 验收用：直接塞装备，看角色身上/弹道上有没有对应的变化。
			#   --gear=boots,shield  只穿这两件
			#   --gear=all           六件全上
			_auto = true
			_candy = 60
			var parts := a.split("=")
			var want: Array = []
			if parts.size() > 1:
				if String(parts[1]) == "all":
					want = Items.ORDER.duplicate()
				else:
					want = String(parts[1]).split(",")
			for id in want:
				if Items.LIST.has(String(id)) and _owned.size() < Items.MAX_SLOTS:
					_owned.append(String(id))
		elif a.begins_with("--vat"):
			# 存糖演示：把主角搬到 1 号糖罐边上并塞满口袋，用来截"液面在涨"的图。
			# 正常游玩不会走这条路。
			var parts := a.split("=")
			_demo_run = true
			_vat_demo = 0.0 if parts.size() < 2 else float(parts[1])
		elif a == "--win":
			# 验收用：2.2s 后直接结算成"开席"，截结算卡
			_demo_run = true
			_win_demo = 2.2
		elif a == "--lose":
			# 验收用：把糖心压到 1 再挨一次致命伤，走真实的失败分支而不是伪造面板
			_revives = 1
			_demo_run = true
			_lose_demo = 2.2
		elif a == "--spit":
			# 验收用：三只投手排成一列，检查青色辨识度与弹道可读性
			_demo_run = true
			_spit_demo = true
		elif a == "--combo":
			# 验收用：主角周围放一圈小兵，按 nova→stone 顺序自动放招，
			# 分别截"糖霜挂上"和"焦糖脆裂"两个瞬间
			_demo_run = true
			_combo_demo = true
		elif a == "--shield":
			# 验收用：定时起盾，专门看球壳有没有把主角整个糊成一颗亮球
			_demo_run = true
			_shield_demo = true
		elif a == "--elite":
			# 验收用：在主角旁边固定放两只精英兵 + 两只小兵，
			# 用来确认"紫调 + 放大"这套区分在真实场景里真的看得出来
			_demo_run = true
			_elite_demo = true
		elif a == "--restart":
			# 验收用：3.6s 后走一遍"再来一局"，确认场景真的重开了、
			# 而且时间倍率被拉回 1.0（漏了这一步下一局会像在糖浆里走路）
			_demo_run = true
			_restart_demo = 3.6
		elif a == "--bot":
			# 端到端验收：一个会存糖、会买装备的机器人跑完整一局
			_bot = true
		elif a == "--record":
			# 让机器人局也写存档：只用来验证留存链路，日常平衡测试别开
			_record = true
		elif a.begins_with("--botbuy"):
			# 对照实验用：控制机器人买几件装备。
			#   0 = 一件不买（衡量"没有装备能不能赢"）
			#   6 = 买满（衡量"装备到底值不值"）
			# 没有这个开关就只能测一条路径，永远回答不了"装备有没有用"。
			var pb := a.split("=")
			_bot_gear_n = 2 if pb.size() < 2 else int(pb[1])
			_bot = true
		elif a.begins_with("--corner"):
			# 验收用：主角按到世界四角（tl/tr/bl/br），专查"贴边时被 HUD 压住"这类问题。
			# 只在演示局里跑，不刷怪、不写存档。
			_demo_run = true
			var pc := a.split("=")
			_corner = String(pc[1]) if pc.size() > 1 else "br"
		elif a.begins_with("--tier"):
			# 验收用：直接把时钟拨到第 N 波，看精英兵和加压提示
			var parts2 := a.split("=")
			if parts2.size() > 1:
				_elapsed = Balance.TIER_EVERY * (float(parts2[1]) - 1.0) + 0.1
	# 菜单默认规则：无参数正常启动先选人；任何验收参数默认跳过菜单（保持旧行为），
	# 只有显式 --menu / --heroprobe 才强制显示选人界面。
	var no_args := OS.get_cmdline_user_args().is_empty()
	var resume_battle := Hud._resume_after_restart and not Hud._restart_to_menu
	Hud._resume_after_restart = false
	Hud._restart_to_menu = false
	if _heroprobe_demo or _menu_want:
		_in_menu = true
		if _hero_arg == "":
			hero_id = Records.hero_pref()
	elif no_args:
		# 「再来一局」直接沿用上次英雄开打；只有暂停页「返回选人」（或首次启动）才进选人
		_in_menu = not resume_battle
		hero_id = Records.hero_pref()
	elif _hero_arg == "":
		hero_id = "sugar"
	if _vat_demo >= 0.0 and _vats.size() > 0:
		var v0: Node2D = _vats[0]
		hero.position = v0.global_position + Vector2(58, 74)
		_candy = 60
		_vat_fill = _vat_demo
		for vv in _vats:
			vv.set("fill", _vat_fill)
			vv.queue_redraw()
		if camera != null:
			camera.position = v0.global_position + Vector2(0, -40)
		print("[VATDEMO] fill=", _vat_fill, " at ", v0.global_position)
	if _corner != "":
		# 直接把人和相机一起按到角落：相机跟随是插值的，只挪人不挪相机
		# 会拍到"还在路上"的假象，验收就白做了。
		var sv := _corner.substr(0, 1)          # t / b
		var sh := _corner.substr(1, 1)          # l / r
		var cx := 40.0 if sh == "l" else WORLD.x - 40.0
		var cy := 40.0 if sv == "t" else WORLD.y - 40.0
		hero.position = Vector2(cx, cy)
		hero.face_to(1.0 if cx < WORLD.x * 0.5 else -1.0)
		if camera != null:
			camera.position = hero.position + Vector2(0, -30)
		print("[CORNER] hero=", hero.position, " cam=", camera.position)
	_bind_gear()
	_apply_hero(hero_id, false)
	_build_arrow()
	Sfx.start_bgm()
	if _in_menu and hud != null:
		hud.open_menu(hero_id)
	if _codex_want and hud != null:
		hud.open_codex(true)
	if _in_menu:
		_apply_pause()
	if _bossfx_demo:
		_setup_bossfx_demo()
	if _p2demo:
		_setup_bossfx_demo()
		_run_p2demo()
	if _tgprobe_demo:
		_setup_tgprobe()
	if _rage_demo and boss != null:
		boss.hp = boss.max_hp * 0.30
		boss._bar.queue_redraw()
	if _shop_demo and hud != null:
		hud.open_shop(true)
	if _spit_demo:
		# 三只投手排成一列：验收"青色是否够显眼""弹道能不能躲"
		for i in 3:
			var s3 := Unit.new()
			s3.setup("spitter", 1)
			s3.position = hero.position + Vector2(180.0, -90.0 + float(i) * 90.0)
			entities.add_child(s3)
			creeps.append(s3)
	if _elite_demo:
		# 左边小兵、右边精英：同一个画面里对比，才能判断"区分度"到底够不够
		for i in 2:
			var b := Unit.new()
			b.setup("brute", 1)
			b.position = hero.position + Vector2(118.0 + float(i) * 86.0,
				-36.0 + float(i) * 74.0)
			entities.add_child(b)
			creeps.append(b)
		for i in 2:
			var c2 := Unit.new()
			c2.setup("creep", 1)
			c2.position = hero.position + Vector2(-132.0 - float(i) * 78.0,
				44.0 + float(i) * 58.0)
			entities.add_child(c2)
			creeps.append(c2)
	if _combo_demo:
		# 一圈小兵围在主角周围：nova 能一次挂上多个，stone 再一次脆裂多个
		for i in 6:
			var a := TAU * float(i) / 6.0
			var cc := Unit.new()
			cc.setup("creep", 1)
			cc.position = hero.position + Vector2(cos(a) * 96.0, sin(a) * 70.0)
			entities.add_child(cc)
			creeps.append(cc)
		_combo_t = 0.0
	if _atkprobe_demo or _atkdemo:
		_setup_atk_demo()
	print("[WORLD] v0.2 units=", 1 + creeps.size() + 1, " proj=", _proj != null,
		" gear=", _owned)
	if _lifecycle_check:
		_selfcheck_lifecycle()
	if _pause_demo:
		_run_pause_demo()
	if _pausehold_demo:
		_run_pausehold_demo()
	if _hitprobe_demo:
		_run_hitprobe_demo()
	if _shopprobe_demo:
		_run_shopprobe_demo()
	if _touchprobe_demo:
		_run_touchprobe_demo()
	if _resprobe_demo:
		_run_resprobe_demo()
	if _heroprobe_demo:
		_run_heroprobe_demo()
	if _atkprobe_demo:
		_run_atkprobe_demo()
	if _fxprobe_demo:
		_run_fxprobe_demo()
	if _p2probe_demo:
		_run_p2probe_demo()


## --pause：按一次暂停、停两秒、再继续。三件事一起验：
## 遮罩画得出来、暂停期间局内时间真的不动、继续之后时间接着走。
## 定时器必须 process_always=true：树都冻住了，普通 timer 根本不会到点。
func _run_pause_demo() -> void:
	await get_tree().create_timer(1.6, true, false, true).timeout
	var t0 := _elapsed
	_set_user_paused(true)
	await get_tree().create_timer(2.0, true, false, true).timeout
	var t1 := _elapsed
	print("[PAUSE_DEMO] 冻住 2s：elapsed ", snappedf(t0, 0.01), " -> ", snappedf(t1, 0.01),
		" paused=", get_tree().paused, " hud=", hud._paused_ui if hud != null else "null",
		" -> ", "PASS" if absf(t1 - t0) < 0.001 and get_tree().paused else "FAIL")
	if _codex_want and hud != null:
		hud.open_codex(true)
	_set_user_paused(false)
	if _codex_want and hud != null:
		hud.open_codex(false)
	await get_tree().create_timer(1.4, true, false, true).timeout
	print("[PAUSE_DEMO] 继续后 elapsed=", snappedf(_elapsed, 0.01),
		" paused=", get_tree().paused, " -> ",
		"PASS" if not get_tree().paused and _elapsed > t1 else "FAIL")


## --pausehold：真机上最烦的一种"回来人自己跑了"。
## 手指压着摇杆时切后台，系统不保证补发 touch-up，摇杆就停在最后一个方向；
## 回前台一解冻，主角自己往那个方向走，玩家什么都没按。
## 这里直接打 hud 的输入入口造出"拖动中"的状态，再挂起/恢复，检查手指状态有没有清干净。
func _run_pausehold_demo() -> void:
	await get_tree().create_timer(1.2, true, false, true).timeout
	var home: Vector2 = hud._joy_home
	hud._press(0, home)
	hud._drag(0, home + Vector2(160.0, 0.0))
	await get_tree().physics_frame
	await get_tree().physics_frame
	var j0 := _joy
	var p0: Vector2 = hero.global_position
	_set_bg_paused(true)                       # 切后台：手指没松
	await get_tree().create_timer(0.8, true, false, true).timeout
	_set_bg_paused(false)
	await get_tree().create_timer(0.6, true, false, true).timeout
	var j1 := _joy
	var drift := hero.global_position.distance_to(p0)
	var ok := j1.length() < 0.01 and hud._joy_index == -2
	print("[PAUSEHOLD] 拖动时 joy=", snappedf(j0.length(), 0.01),
		" → 恢复后 joy=", snappedf(j1.length(), 0.01),
		" idx=", hud._joy_index, " drift=", snappedf(drift, 1), "px -> ",
		"PASS" if ok else "FAIL")


## --hitprobe：右上角三个设置键（暂停/静音/糖铺）到底有多好点。
## 三件事：图标范围内必须命中自己；44pt 热区环上不能有"死区"；热区外不能还是自己。
## 同时用旧规则（圆×1.35，且先到先得）跑同一组采样，把"改前差多少"量出来。
## --resprobe：结算卡自适应布局断言。
## 三种版式各自钉死一个形状：16:9 必须与原版逐像素一致、4:3 按 1.12 放大、
## 长屏（20:9/21:9）两栏 760x380；外加"卡在界内 / 按钮在卡内 / 居中"和
## 刘海安全区下卡片让开左 56u（中心右移 28u）的断言。
func _run_resprobe_demo() -> void:
	await get_tree().create_timer(0.6, true, false, true).timeout
	var ok := true
	var w0: float = hud._w
	var h0: float = hud._h
	var specs := [
		["16:9", Vector2(1280, 720)],
		["4:3", Vector2(1280, 960)],
		["16:10", Vector2(1280, 800)],
		["20:9", Vector2(1600, 720)],
		["21:9", Vector2(1867, 720)],
		["小窗", Vector2(960, 540)],
	]
	for sp: Array in specs:
		var name := String(sp[0])
		var sz: Vector2 = sp[1]
		hud._layout_size(sz)
		var card: Rect2 = hud._res_card
		var btn: Rect2 = hud._res_btn
		var want_wide: bool = sz.x / sz.y >= Hud.RES_WIDE_AT
		var inside: bool = card.position.x >= -0.01 and card.position.y >= -0.01 \
			and card.end.x <= sz.x + 0.01 and card.end.y <= sz.y + 0.01
		var btn_in: bool = card.grow(0.01).encloses(btn)
		var centered: bool = card.get_center().distance_to(sz * 0.5) < 0.5
		var wide_ok: bool = hud._res_wide == want_wide
		var hit_ok: bool = hud._result_btn_rect() == btn and btn.has_point(btn.get_center())
		var shape_ok := true
		if name == "16:9":
			shape_ok = is_equal_approx(hud._res_s, 1.0) and absf(card.size.x - 430.0) < 0.1 \
				and absf(card.size.y - 404.0) < 0.1 \
				and btn.position.distance_to(Vector2(459.0, 488.0)) < 0.1
		elif name == "4:3":
			shape_ok = absf(hud._res_s - 1.12) < 0.001 and absf(card.size.y - 452.48) < 0.1
		elif name == "20:9" or name == "21:9":
			shape_ok = hud._res_wide and absf(card.size.x - 760.0) < 0.1 \
				and absf(card.size.y - 380.0) < 0.1
		var row_ok: bool = inside and btn_in and centered and wide_ok and hit_ok and shape_ok
		if not row_ok:
			ok = false
		print("[RESPROBE] ", name, " ", int(sz.x), "x", int(sz.y), " 两栏=", hud._res_wide,
			" s=", snappedf(hud._res_s, 0.001), " 卡=", snappedf(card.size.x, 0.1), "x",
			snappedf(card.size.y, 0.1), " 居中=", centered, " 在界内=", inside,
			" 按钮在卡内=", btn_in, " -> ", "PASS" if row_ok else "FAIL")

	# 安全区：长屏横屏刘海只在左侧占 56u 时，卡片中心应右移 28u，且左缘不压进刘海
	hud._layout_size(Vector2(1600, 720))
	hud._pad_l = 56.0
	hud._layout_result()
	var card2: Rect2 = hud._res_card
	var shift := card2.get_center().x - 800.0
	var safe_ok: bool = absf(shift - 28.0) < 0.1 and card2.position.x >= 56.0
	if not safe_ok:
		ok = false
	print("[RESPROBE] 刘海 56u 卡片右移=", snappedf(shift, 0.1), "（应 28） left=",
		snappedf(card2.position.x, 0.1), " >= 56 -> ", "PASS" if safe_ok else "FAIL")
	hud._pad_l = 0.0
	hud._layout_size(Vector2(w0, h0))
	print("[RESPROBE] 全部 -> ", "PASS" if ok else "FAIL")


func _run_hitprobe_demo() -> void:
	await get_tree().create_timer(0.6, true, false, true).timeout
	# 按最保守的 iPhone SE 横屏算：屏高 375pt / 逻辑高 720 → 1u≈0.521pt
	var to_pt := 375.0 / 720.0
	var floor_r: float = hud.settings_hit_floor()
	print("[HITPROBE] 1u≈", snappedf(to_pt, 0.001), "pt（iPhoneSE 横屏，最保守）；44pt 目标 d=",
		snappedf(44.0 / to_pt, 1), "u")
	var ok := true
	var new_cov := 0
	var old_cov := 0
	var specs := [
		["pause", hud._pause_btn_c, hud._pause_btn_r],
		["mute", hud._mute_btn_c, hud._mute_btn_r],
		["shop", hud._shop_btn_c, hud._shop_btn_r],
	]
	for sp: Array in specs:
		var name := String(sp[0])
		var c: Vector2 = sp[1]
		var r: float = sp[2]
		var hr := maxf(r * 1.4, floor_r)
		var old_r := r * 1.35
		print("[HITPROBE] %-5s 视觉 d=%.1fu (%.1fpt)  旧热区 d=%.1fu (%.1fpt)  新热区 d=%.1fu (%.1fpt)" % [
			name, r * 2.0, r * 2.0 * to_pt, old_r * 2.0, old_r * 2.0 * to_pt, hr * 2.0, hr * 2.0 * to_pt])
		for k in 8:
			var dir := Vector2(cos(TAU * float(k) / 8.0), sin(TAU * float(k) / 8.0))
			# 图标内部：必须是自己
			var inner: String = hud.settings_hit(c + dir * (r * 0.90))
			if inner != name:
				ok = false
				print("  ! 图标内串键 k=", k, " -> ", inner)
			# 44pt 环：必须有着落；顺带统计旧规则覆盖
			var p_ring: Vector2 = c + dir * (hr * 0.97)
			if hud.settings_hit(p_ring) != "":
				new_cov += 1
			if _old_hit(p_ring) != "":
				old_cov += 1
			# 热区外 1.2 倍：不能再命中自己
			var out: String = hud.settings_hit(c + dir * (hr * 1.20))
			if out == name:
				ok = false
				print("  ! 热区外仍命中自己 k=", k)
	print("[HITPROBE] 44pt 环覆盖 旧=", old_cov, "/24  新=", new_cov, "/24",
		" ; 全部断言 -> ", "PASS" if ok and new_cov == 24 else "FAIL")

	# 端到端：环上按暂停 → 冻住；点任意处 → 解冻
	var pause_p: Vector2 = hud._pause_btn_c + Vector2(-hud.settings_hit_floor() * 0.9, 0.0)
	hud._press(0, pause_p)
	await get_tree().create_timer(0.12, true, false, true).timeout
	var paused_ok: bool = get_tree().paused
	hud._press(0, Vector2(hud._w * 0.5, hud._h * 0.5))
	await get_tree().create_timer(0.12, true, false, true).timeout
	var resumed_ok: bool = not get_tree().paused
	print("[HITPROBE] 环上按暂停 paused=", paused_ok, " resume=", resumed_ok, " ",
		"PASS" if paused_ok and resumed_ok else "FAIL")

	# 端到端：环上按静音/糖铺，必须真的触发（不只是命中函数算对）
	var had_cfg := FileAccess.file_exists("user://settings.cfg")
	var was_muted: bool = Sfx.muted
	hud._press(0, hud._mute_btn_c + Vector2(0.0, -hud.settings_hit_floor() * 0.9))
	await get_tree().process_frame
	var muted_ok: bool = Sfx.muted != was_muted
	Sfx.set_muted(was_muted)
	if not had_cfg:
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://settings.cfg"))
	print("[HITPROBE] 环上按静音 muted ", was_muted, " -> ", not was_muted, " ",
		"PASS" if muted_ok else "FAIL")
	var shop_p: Vector2 = hud._shop_btn_c + Vector2(0.0, hud.settings_hit_floor() * 0.9)
	hud._press(0, shop_p)
	await get_tree().process_frame
	var opened: bool = hud._shop_open
	# 设置键有 260ms 连点去抖：关店要等窗口过去，否则第二下会被当成双击吞掉
	await get_tree().create_timer(0.30, true, false, true).timeout
	hud._press(0, shop_p)
	await get_tree().process_frame
	var closed: bool = not hud._shop_open
	print("[HITPROBE] 环上按糖铺 open=", opened, " close=", closed, " ",
		"PASS" if opened and closed else "FAIL")
	if not (muted_ok and opened and closed):
		print("[HITPROBE] E2E -> FAIL")


## --shopprobe：糖铺从"单列 6 行"重做成"两列 3 行"后的验收。
## 三件事：① 每张卡高度/触控带到没到 44pt（按最保守的 iPhone SE 横屏折算）；
## ② 卡片四角、两卡之间的缝隙、面板外，命中归谁；③ 真按下去买的是不是那件。
## 顺带确认面板没有压到右下主技能热区。
func _run_shopprobe_demo() -> void:
	await get_tree().create_timer(0.6, true, false, true).timeout
	_candy = 60
	hud.set_candy(_candy, 0.0)
	hud.open_shop(true)
	await get_tree().process_frame
	var to_pt := 375.0 / 720.0
	var floor_u := 44.0 / to_pt
	var cards: Array[Rect2] = hud._shop_cards
	var ok := true
	print("[SHOPPROBE] 1u≈", snappedf(to_pt, 0.001), "pt；44pt=", snappedf(floor_u, 1),
		"u；面板 ", hud._shop_panel.size, " 卡片 ", cards.size(), " 张×",
		Hud.SHOP_COLS, " 列")

	# ① 尺寸与排布
	for k in cards.size():
		var rc: Rect2 = cards[k]
		var h_pt := rc.size.y * to_pt
		var band_pt := (rc.size.y + Hud.SHOP_GAP) * to_pt
		print("[SHOPPROBE] #%d %-5s %.0fx%.0fu = %.1fpt 高 / 触控带 %.1fpt" % [
			k, String(Items.ORDER[k]), rc.size.x, rc.size.y, h_pt, band_pt])
		if h_pt < 44.0 or band_pt < 44.0:
			ok = false
			print("  ! 高度/触控带不足 44pt")
		if not hud._shop_panel.encloses(rc):
			ok = false
			print("  ! 卡片越出面板")
		for j in range(k + 1, cards.size()):
			if rc.intersects(cards[j]):
				ok = false
				print("  ! 与 #", j, " 重叠")
	# 列/行结构：每行两张、对齐
	for k in cards.size():
		var row := int(k / Hud.SHOP_COLS)
		var col := k % Hud.SHOP_COLS
		if col == 1 and not is_equal_approx(cards[k].position.y, cards[k - 1].position.y):
			ok = false
			print("  ! 同行不对齐 #", k)
		if row > 0 and not is_equal_approx(cards[k].position.x, cards[k - Hud.SHOP_COLS].position.x):
			ok = false
			print("  ! 同列不对齐 #", k)

	# ② 不挡右下主技能热区（_press 用 r*1.18 做真实命中半径）
	var main_c: Vector2 = hud._btn_centers[0]
	var main_r: float = hud._btn_radii[0] * 1.18
	var clearance := (main_c.y - main_r) - hud._shop_panel.end.y
	print("[SHOPPROBE] 面板底=", snappedf(hud._shop_panel.end.y, 1), "u  主技能热区顶=",
		snappedf(main_c.y - main_r, 1), "u  余量=", snappedf(clearance, 1), "u -> ",
		"PASS" if clearance >= 0.0 else "FAIL")
	if clearance < 0.0:
		ok = false

	# ③ 命中归属：中心 + 四角内缩 8u 必须是自己；缝隙中点归相邻那张
	var hit_bad := 0
	for k in cards.size():
		var rc: Rect2 = cards[k]
		var probes: Array[Vector2] = [
			rc.get_center(),
			rc.position + Vector2(8.0, 8.0),
			Vector2(rc.end.x - 8.0, rc.position.y + 8.0),
			Vector2(rc.position.x + 8.0, rc.end.y - 8.0),
			rc.end - Vector2(8.0, 8.0),
		]
		for p in probes:
			if hud.shop_hit(p) != k:
				hit_bad += 1
				ok = false
				print("  ! 卡 #", k, " 内点 ", p, " 命中 ", hud.shop_hit(p))
		if k % Hud.SHOP_COLS < Hud.SHOP_COLS - 1 and k + 1 < cards.size():
			var gap_p := Vector2(rc.end.x + Hud.SHOP_GAP * 0.5, rc.get_center().y)
			if hud.shop_hit(gap_p) != k + 1:
				hit_bad += 1
				ok = false
				print("  ! 卡 #", k, " 右缝命中 ", hud.shop_hit(gap_p))
		if k + Hud.SHOP_COLS < cards.size():
			var gap_v := Vector2(rc.get_center().x, rc.end.y + Hud.SHOP_GAP * 0.5)
			if hud.shop_hit(gap_v) != k + Hud.SHOP_COLS:
				hit_bad += 1
				ok = false
				print("  ! 卡 #", k, " 下缝命中 ", hud.shop_hit(gap_v))
	if hud.shop_hit(Vector2(4.0, 4.0)) != -1:
		hit_bad += 1
		ok = false
		print("  ! 面板外仍命中卡片")
	print("[SHOPPROBE] 命中归属 卡片内×", cards.size() * 5, "+缝隙+面板外 错=", hit_bad,
		" -> ", "PASS" if hit_bad == 0 else "FAIL")

	# ④ 端到端：真按下去，买到的必须是目标那件；再点一次（已购）不能再扣糖/占格
	var bought: Array[String] = []
	var cap := func(id: String) -> void: bought.append(id)
	hud.item_buy.connect(cap)
	var e2e_bad := 0
	var candy0 := _candy
	var spent := 0
	for k in cards.size():
		var rc: Rect2 = cards[k]
		var want := String(Items.ORDER[k])
		var cost := int(Items.info(want)["cost"])
		# 中心：首次购买
		bought.clear()
		hud._press(0, rc.get_center())
		await get_tree().process_frame
		spent += cost
		if bought.is_empty() or bought[bought.size() - 1] != want:
			e2e_bad += 1
			ok = false
			print("  ! 点 #", k, " 应发 ", want, " 实发 ", bought)
		if _owned.count(want) != 1 or _candy != candy0 - spent:
			e2e_bad += 1
			ok = false
			print("  ! 首次购买异常 #", k, " 持有=", _owned.count(want),
				" 糖=", _candy, " 期望=", candy0 - spent)
		# 右下角内缩 10u：已购卡，不能再买一次
		var c_mid := _candy
		var n_mid := _owned.size()
		bought.clear()
		hud._press(0, rc.end - Vector2(10.0, 10.0))
		await get_tree().process_frame
		if _owned.count(want) != 1 or _candy != c_mid or _owned.size() != n_mid:
			e2e_bad += 1
			ok = false
			print("  ! 已购重复购买 #", k, " 持有=", _owned.count(want),
				" 糖 ", c_mid, "->", _candy, " 格数 ", n_mid, "->", _owned.size())
	hud.item_buy.disconnect(cap)
	print("[SHOPPROBE] 端到端 买6件(糖 ", candy0, "->", _candy, ") + 已购重点6次 错=",
		e2e_bad, " -> ", "PASS" if e2e_bad == 0 else "FAIL")
	print("[SHOPPROBE] 全部 -> ", "PASS" if ok else "FAIL")


## --touchprobe：真机触屏边界三条。
## A 同按钮双指：第二根手指不能重复触发技能，也不能抢走按下态（先松它会提前弹起）；
## B 旋转/分屏：按住摇杆+技能键时坐标空间变了，回来不能自己走、按键不能卡住；
## C 结算快速双击「再来一局」：同帧第二下不能重复重开；跨场景 reload 的第二下
##   会落进新局，而结算按钮左半正好在起杆区，不拦会让主角自己走（phase 0→1 续跑）。
func _run_touchprobe_demo() -> void:
	if int(Engine.get_meta("tp_phase", 0)) == 1:
		_touchprobe_after_restart()
		return
	await get_tree().create_timer(0.6, true, false, true).timeout
	var ok := true

	# ---- A 同按钮双指 ----
	var hits := [0]
	var on_skill := func(_i: int) -> void: hits[0] += 1
	hud.skill_pressed.connect(on_skill)
	var b0: Vector2 = hud._btn_centers[0]
	hud._press(0, b0)
	hud._press(1, b0 + Vector2(6.0, 3.0))
	await get_tree().process_frame
	var dup_ok: bool = hits[0] == 1
	# 先抬第二根：第一根还压着，按下态不能弹起
	hud._release(1)
	var held_ok: bool = bool(hud._btn_down.get(0, false)) and hud._btn_touch.has(0) and not hud._btn_touch.has(1)
	hud._release(0)
	var clear_ok: bool = hud._btn_down.is_empty() and hud._btn_touch.is_empty()
	hud.skill_pressed.disconnect(on_skill)
	var a_ok := dup_ok and held_ok and clear_ok
	print("[TOUCHPROBE] A 同键双指 触发=", hits[0], "(应 1) 抬第二根仍按住=", held_ok,
		" 全抬清空=", clear_ok, " -> ", "PASS" if a_ok else "FAIL")
	if not a_ok:
		ok = false

	# ---- B 旋转：按住摇杆 + 技能键时改变逻辑视口 ----
	var w0: float = hud._w
	var h0: float = hud._h
	var home: Vector2 = hud._joy_home
	hud._press(2, home)
	hud._drag(2, home + Vector2(hud._joy_base_r * 0.8, 0.0))
	hud._press(3, hud._btn_centers[1])
	await get_tree().physics_frame
	var j0 := _joy
	hud._layout_size(Vector2(h0, w0))        # 模拟横→竖
	await get_tree().process_frame
	var j1 := _joy
	var rot_ok: bool = j1.length() < 0.01 and hud._joy_index == -2 \
		and hud._btn_touch.is_empty() and hud._btn_down.is_empty()
	hud._release(2)
	hud._release(3)
	hud._layout_size(Vector2(w0, h0))        # 转回来
	await get_tree().process_frame
	var back_ok: bool = hud._joy_home.distance_to(home) < 0.01 \
		and is_equal_approx(hud._w, w0) and is_equal_approx(hud._h, h0)
	var b_ok := rot_ok and back_ok
	print("[TOUCHPROBE] B 旋转 拖杆joy=", snappedf(j0.length(), 0.01), " → 旋转后 joy=",
		snappedf(j1.length(), 0.01), " idx=", hud._joy_index, " 清触摸=", rot_ok,
		" 转回还原=", back_ok, " -> ", "PASS" if b_ok else "FAIL")
	if not b_ok:
		ok = false

	# ---- D 设置键连点去抖：按下即触发的三个开关，双击不能把自己翻回去 ----
	var had_cfg := FileAccess.file_exists("user://settings.cfg")
	var was_muted: bool = Sfx.muted
	hud._press(4, hud._mute_btn_c)
	hud._press(5, hud._mute_btn_c)
	await get_tree().process_frame
	var mute_ok: bool = Sfx.muted != was_muted
	hud._muted = was_muted
	Sfx.set_muted(was_muted)
	hud._shop_layer.queue_redraw()
	if not had_cfg:
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://settings.cfg"))
	var shop0: bool = hud._shop_open
	hud._press(6, hud._shop_btn_c)
	hud._press(7, hud._shop_btn_c)
	await get_tree().process_frame
	var shop_ok: bool = hud._shop_open != shop0
	if hud._shop_open:
		hud.open_shop(false)
	hud._press(8, hud._pause_btn_c)
	hud._press(9, hud._pause_btn_c)
	await get_tree().process_frame
	var pause_stays: bool = get_tree().paused and hud._paused_ui
	hud._press(10, Vector2(hud._w * 0.5, hud._h * 0.5))
	await get_tree().process_frame
	var resume_ok: bool = not get_tree().paused and not hud._paused_ui
	var d_ok := mute_ok and shop_ok and pause_stays and resume_ok
	print("[TOUCHPROBE] D 设置键双击 静音只翻一次=", mute_ok, " 糖铺只翻一次=", shop_ok,
		" 双击暂停仍停=", pause_stays, " 点中间恢复=", resume_ok, " -> ", "PASS" if d_ok else "FAIL")
	if not d_ok:
		ok = false

	# ---- C 双击「再来一局」：先走到结算卡按钮可点 ----
	_finish(true)
	await get_tree().create_timer(2.3, true, false, true).timeout
	var btn := hud._result_btn_rect()
	var click_p := Vector2(btn.position.x + 12.0, btn.get_center().y)
	var ready_ok: bool = hud._result != 0 and hud._res_t > 0.99 and click_p.x <= hud._zone_w
	Engine.set_meta("tp_btn", click_p)
	Engine.set_meta("tp_ab_ok", ok and ready_ok)
	Engine.set_meta("tp_phase", 1)
	print("[TOUCHPROBE] C 结算就绪=", ready_ok, " 点击点x=", snappedf(click_p.x, 1),
		"/起杆区右界=", snappedf(hud._zone_w, 1), " A/B -> ", "PASS" if ok else "FAIL")
	hud._press(0, click_p)
	# 同帧第二根手指：_restarting 锁应吞掉，不能再次请求 reload
	hud._press(1, click_p)


## 重开后的新场景续跑 C：新局刚出来就按按钮原位置，必须被静默窗吞掉；
## 窗过期后同一个点应正常起杆（证明不是永久禁触控）。
func _touchprobe_after_restart() -> void:
	var ab_ok := bool(Engine.get_meta("tp_ab_ok", false))
	var p: Vector2 = Engine.get_meta("tp_btn", Vector2.ZERO)
	# 新场景一就绪立刻按（不等待）：此时一定还在 300ms 静默窗内，不能起杆
	hud._press(0, p)
	await get_tree().process_frame
	var blocked_ok: bool = hud._joy_index == -2 and hud._btn_touch.is_empty() 		and hud._btn_down.is_empty() and not hud._shop_open and hud._result == 0
	print("[TOUCHPROBE] C 重开后立刻第二下 joy_index=", hud._joy_index,
		" 被吞=", blocked_ok, " -> ", "PASS" if blocked_ok else "FAIL")
	# 逐帧等到静默窗真正过期（+40ms 余量）。不用 create_timer：
	# 刚 reload 完的场景首帧可能卡 100ms+，定时器与真实时钟会错位，测试本身会飘。
	var deadline := Hud._restart_guard_until_ms + 40
	while Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	hud._press(0, p)
	await get_tree().process_frame
	var live_ok: bool = hud._joy_index == 0
	hud._release(0)
	var state_ok: bool = hud._joy_index == -2
	Engine.set_meta("tp_phase", 2)
	print("[TOUCHPROBE] C 静默窗后同点起杆 idx=0=", live_ok, " 抬杆清空=", state_ok)
	print("[TOUCHPROBE] 全部 -> ",
		"PASS" if ab_ok and blocked_ok and live_ok and state_ok else "FAIL")


## 旧的热区规则，只给 --hitprobe 做对照：圆×1.35、暂停→静音→糖铺先到先得。
func _old_hit(pos: Vector2) -> String:
	if pos.distance_to(hud._pause_btn_c) <= hud._pause_btn_r * 1.35:
		return "pause"
	if pos.distance_to(hud._mute_btn_c) <= hud._mute_btn_r * 1.35:
		return "mute"
	if pos.distance_to(hud._shop_btn_c) <= hud._shop_btn_r * 1.30:
		return "shop"
	return ""


# ---------------------------------------------------------------- 存糖指向
## 拿到糖之后最大的问题不是"怎么打"，而是"罐子在哪"——罐子只有几个、还分散在场地上，
## 屏幕外的罐子玩家根本没概念。所以在主角脚下挂一个指向最近糖罐的箭头，
## 只在"袋里有糖且还没进存糖范围"时出现。
func _build_arrow() -> void:
	_arrow = Node2D.new()
	_arrow.z_index = 38
	_arrow.visible = false
	_arrow.draw.connect(_draw_arrow)
	add_child(_arrow)


func _draw_arrow() -> void:
	# 箭头朝 +X，朝向由节点的 rotation 负责。
	# 距离给到 56：主角脚下那个选中环半径 34，44 的时候箭头会压在环上，
	# 环一动箭头就像在"抖"，读不出方向。
	var bob := sin(Time.get_ticks_msec() * 0.0045) * 3.2
	var d := 56.0 + bob
	for k in 2:
		var off := d + float(k) * 15.0
		var a := 0.92 if k == 0 else 0.42
		_arrow.draw_colored_polygon(PackedVector2Array([
			Vector2(off + 13.0, 0.0), Vector2(off - 8.0, -11.0),
			Vector2(off - 2.5, 0.0), Vector2(off - 8.0, 11.0),
		]), Color(1.0, 0.80, 0.36, a))
		# 一枚暗底描边，压在浅色地砖上也看得清
		_arrow.draw_polyline(PackedVector2Array([
			Vector2(off + 13.0, 0.0), Vector2(off - 8.0, -11.0),
			Vector2(off - 2.5, 0.0), Vector2(off - 8.0, 11.0),
			Vector2(off + 13.0, 0.0),
		]), Color(0.12, 0.09, 0.05, 0.62), 1.3, true)


func _update_arrow() -> void:
	if _arrow == null:
		return
	if _candy <= 0 or hero == null or hero.dead or _result != 0 or _vats.is_empty():
		_arrow.visible = false
		return
	var best: Node2D = null
	var bd := 1e9
	for v in _vats:
		if not is_instance_valid(v):
			continue
		var dd := hero.position.distance_to(v.global_position)
		if dd < bd:
			bd = dd
			best = v
	if best == null or bd <= VAT_RANGE * 1.05:
		_arrow.visible = false
		return
	var to := best.global_position - hero.position
	_arrow.visible = true
	_arrow.position = hero.position + Vector2(0, -14)
	_arrow.rotation = to.angle()
	_arrow.queue_redraw()


# ---------------------------------------------------------------- 顿帧
## 打击感的最后一块：真正"重"的那一下，画面要停一瞬。
## 只用在三个地方——落石命中、石像砸地、主角倒地。
## 每次击杀都顿帧会变成卡顿：攻速 0.3 秒、顿 0.05 秒，等于全程慢了 17%，手感是"黏"不是"沉"。
##
## 计时用 Time.get_ticks_msec 而不是累加 delta：
## 顿帧期间 delta 本身被缩到 0.06 倍，用 delta 计时会把自己拖成 16 倍长。
func hitstop(dur := 0.05) -> void:
	if _result != 0:
		return
	var now := Time.get_ticks_msec()
	if _hitstop_until > 0:
		_hitstop_until = maxi(_hitstop_until, now + int(dur * 1000.0))
		return
	_hitstop_until = now + int(dur * 1000.0)
	_hitstops += 1
	Engine.time_scale = 0.06


func _tick_hitstop() -> void:
	if _hitstop_until <= 0:
		return
	if Time.get_ticks_msec() < _hitstop_until:
		return
	_hitstop_until = 0
	# 结算时的 0.35 倍慢动作不能被这里顶回 1.0，否则收尾那一下会突然加速
	Engine.time_scale = 0.35 if _result != 0 else 1.0


# ---------------------------------------------------------------- 通关机器人
## 场上是否还有挂着糖霜的敌人——机器人据此决定要不要补 stone 吃脆裂。
func _any_sugared() -> bool:
	for c in creeps:
		if not c.dead and c.is_sugared():
			return true
	if boss != null and is_instance_valid(boss) and not boss.dead and boss.is_sugared():
		return true
	return false


func _bot_step(delta: float) -> void:
	_bot_t -= delta
	if _bot_t > 0.0:
		return
	_bot_t = 0.30
	# 1) 装备决策：买满 --botbuy 指定的件数。
	#    门槛必须低于"回罐线"，否则机器人会一颗一颗往罐子里送，
	#    口袋永远攒不到钱——上一版就是这么一次没买还赢了的。
	var want_gear := _owned.size() < _bot_gear_n
	# 下一件要多少钱：攒不够就别急着回罐，否则永远差一颗
	var next_cost := 0
	if want_gear:
		for id in Items.ORDER:
			if not _owned.has(id):
				next_cost = int(Items.info(String(id))["cost"])
				break
	if want_gear and _candy >= maxi(next_cost, 2):
		for id in Items.ORDER:
			if _owned.has(id):
				continue
			if _candy >= int(Items.info(String(id))["cost"]):
				if buy(String(id)):
					_bot_buys += 1
			break
	# 2) 目的：攒够了才回罐（人类不会一颗一颗往回跑），否则去找人打
	var goal := hero.position
	# 买装优先于回罐：门槛必须低于"下一件的价格"是不可能的（要攒钱才能买），
	# 所以回罐线取"下一件价格 + 2"。之前用 cost+1，导致攒到 4 颗就回罐，
	# 永远差两块钱，--botbuy=6 实测只买成 2 件。
	var go_home := _candy >= (next_cost + 2 if want_gear else 5)
	if go_home and not _vats.is_empty():
		var best: Node2D = null
		var bd := 1e9
		for v in _vats:
			if not is_instance_valid(v):
				continue
			var dd := hero.position.distance_to(v.global_position)
			if dd < bd:
				bd = dd
				best = v
		if best != null:
			goal = best.global_position
	else:
		var tgt := _nearest_enemy(hero.position, 900.0)
		if tgt != null:
			goal = tgt.position
	var dv := goal - hero.position
	_joy = Vector2.ZERO if dv.length() < 20.0 else dv.normalized()
	# 3) 技能决策，模拟一个"会连招且会保命"的玩家。
	#    优先级：护盾保命 > stone 吃脆裂 > nova 挂霜 > 普攻。
	#    护盾必须独立判断——之前把它塞进连招循环，结果只有 nova 和 stone
	#    同时冷却好时才可能放盾，机器人几乎不开盾、复活 3 次。那是机器人蠢，
	#    不是游戏难。真人绝不会因为要放连招就不开盾。
	if _shield_t <= 0.0 and float(_cd["shield"]) <= 0.0:
		_cast_skill("shield")
	elif float(_cd["stone"]) <= 0.0 and _any_sugared():
		_cast_skill("stone")   # 有糖霜目标就砸，吃 ×1.75 脆裂
	elif float(_cd["nova"]) <= 0.0 and _bot_combo_step % 2 == 0:
		_bot_combo_step += 1
		_cast_skill("nova")    # 隔一次决策挂一次霜，给 stone 留目标
	else:
		_bot_combo_step += 1
		_attack_now()


# ---------------------------------------------------------------- 新手引导
func _update_hints() -> void:
	if hud == null or _result != 0:
		return
	if _hint_stage == 0:
		if _elapsed > 0.8:
			hud.show_hint("拖动左半屏移动", 3.2)
			_hint_stage = 1
	elif _hint_stage == 1:
		# 玩家一动就推进；一直不动也在 7 秒后放行，别把提示卡成门槛
		if _joy.length() > 0.25 or _elapsed > 7.0:
			hud.show_hint("击杀小兵，糖果会自动进袋", 3.0)
			_hint_stage = 2
	elif _hint_stage == 2:
		if _candy >= 1:
			hud.show_hint("走到糖罐边，糖会自动存进夜宴", 3.6)
			_hint_stage = 3
	elif _hint_stage == 3:
		if _vat_fill > 0.0:
			hud.show_hint("右上角糖罐：花糖买装备", 3.2)
			_hint_stage = 4
	elif _hint_stage == 4:
		if _owned.size() > 0:
			hud.show_hint("存满 %d 颗，夜宴就开席" % Balance.VAT_CAP, 3.4)
			_hint_stage = 5
	elif _hint_stage == 5:
		# 连携是核心机制，但玩家不会自己发现：nova 挂霜后 stone 砸下去有 ×1.75。
		# 放在买过装备之后、局面稳定时教，太早会被前几条引导淹没。
		if _elapsed > 22.0:
			hud.show_hint("糖霜新星裹住敌人 → 焦糖陨石砸下 = 脆裂 ×1.75", 3.8)
			_hint_stage = 6


# ---------------------------------------------------------------- 装备
func _bind_gear() -> void:
	if hero == null:
		return
	_gear_fx = GearFx.new()
	_gear_fx.name = "GearFx"
	hero.add_child(_gear_fx)
	if hud != null:
		hud.item_buy.connect(buy)


## 装备变动的唯一入口：重算加成 → 同步血上限 → 通知视觉层。
## 所有战斗数值都从这里派生，所以买完立刻生效，不需要重启或重开一局。
func _hero_mul(key: String) -> float:
	var hd: Dictionary = Balance.HEROES.get(hero_id, {})
	return float(hd.get(key, 1.0))


## 切换到某位英雄：外观（立绘/光环/轮廓光）+ 数值一起生效。
## persist=true 才写进 Records（首次开局的英雄会被记住，下次选人默认高亮）。
func _apply_hero(id: String, persist := true) -> void:
	if not Balance.HEROES.has(id):
		id = "sugar"
	hero_id = id
	var hd: Dictionary = Balance.HEROES[id]
	if hero != null:
		hero.apply_hero(hd)
	_recalc_stats()
	if hero != null:
		hero.hp = hero.max_hp
	if persist and not _demo_run:
		Records.set_hero(id)
	if hud != null:
		hud.set_hero(id)
	if hero != null:
		print("[HERO] apply=", hero_id, " hp=", snappedf(hero.max_hp, 0.1),
			" spd=", snappedf(hero_speed(), 0.1), " atk=", snappedf(atk_dmg(), 0.1),
			" cd=", snappedf(atk_cd(), 0.001), " range=", snappedf(atk_range(), 0.1))


## 选人界面点卡片：只换预览，不关菜单、不写存档
func _preview_hero(id: String) -> void:
	if not Balance.HEROES.has(id) or not _in_menu:
		return
	_apply_hero(id, false)


## 选人界面点「开始守夜」：英雄落盘、关菜单、局内开始计时
func _start_from_menu(id: String) -> void:
	if not _in_menu:
		return
	_apply_hero(id, true)
	_in_menu = false
	_apply_pause()
	if hud != null:
		hud.close_menu()
		_sync_hud()
	_joy = Vector2.ZERO
	_hero_vel = Vector2.ZERO
	_hint_stage = 0
	Sfx.play("buy", -6.0, 0.92)
	print("[HERO] start=", hero_id, " battle begins")


func _recalc_stats() -> void:
	_stats = Items.stats(_owned)
	if hero == null:
		return
	var new_max: float = Balance.HP["hero"] * _hero_mul("hp_mul") + float(_stats["hp"])
	var gain: float = new_max - hero.max_hp
	if gain > 0.0:
		# 加血上限时当前血同步补上，否则买"生命 +220"当场看不出任何变化
		hero.hp += gain
	hero.max_hp = new_max
	hero.hp = clampf(hero.hp, 0.0, hero.max_hp)
	if _gear_fx != null:
		_gear_fx.set_gear(_owned, _stats)
	if hud != null:
		hud.set_gear(_owned, _stats)


## 买装备。返回 false 表示买不了（糖不够 / 格子满 / 已买过 / 已死）。
func buy(id: String) -> bool:
	if hero == null or hero.dead:
		return false
	# 已拥有的直接拒绝：糖铺里点到已购卡片（手滑多点一下、或双击）不能重复扣糖，
	# 更不能把同一件反复塞进 _owned 吃满 6 格，让后面的装备永远买不了。
	if _owned.has(id):
		return false
	if _owned.size() >= Items.MAX_SLOTS:
		Sfx.play("deny", -8.0)
		if hud != null:
			hud.show_banner("装备栏已满")
		return false
	var it: Dictionary = Items.info(id)
	if it.is_empty():
		return false
	var cost := int(it["cost"])
	if _candy < cost:
		Sfx.play("deny", -8.0)
		if hud != null:
			hud.show_banner("糖不够（需 %d）" % cost)
		return false
	_candy -= cost
	_owned.append(id)
	_recalc_stats()
	Sfx.play("buy", -4.0)
	# 买到的瞬间必须有反馈：脚下的环 + 身上炸开的糖屑 + 震一下
	var col: Color = it["color"]
	Fx.ring(self, hero.position, col, 88.0, 0.52, true)
	Fx.burst(self, hero.position + Vector2(0, -float(hero.def["height"]) * 0.55), col, 20, 260.0, true)
	_shake = maxf(_shake, 0.30)
	if hud != null:
		hud.show_banner("%s · 已装备" % String(it["name"]))
	return true


# ---- 派生数值：所有战斗代码都走这里，不再直接读 Balance ----
func atk_dmg() -> float:
	return (Balance.HERO_ATK_DMG + float(_stats["atk"])) * _hero_mul("atk_mul")


func atk_cd() -> float:
	return Balance.HERO_ATK_CD * _hero_mul("atk_cd_mul") / (1.0 + float(_stats["as"]))


func atk_range() -> float:
	return (Balance.HERO_ATK_RANGE + float(_stats["range"])) * _hero_mul("range_mul")


func hero_speed() -> float:
	return float(Balance.SPEED["hero"]) * _hero_mul("speed_mul") * (1.0 + float(_stats["ms"]))


func hero_regen() -> float:
	return Balance.HERO_REGEN + float(_stats["regen"])


# ---------------------------------------------------------------- 地面
func _build_ground() -> void:
	ground = Sprite2D.new()
	ground.name = "Ground"
	# 地面是纯 RGB 不透明贴图：存 JPEG q92（1.4MB）而不是 PNG（6.8MB），
	# 肉眼看不出差别，但仓库和安装包都小 5MB，弱网推送也不会卡死。
	ground.texture = load("res://assets/map/ground.jpg")
	ground.centered = false
	# 地面要比场地大一圈（见 CAM_PAD）：相机在贴边时还得能把主角放在画面中间。
	# 这里直接把同一张图等比放大，而不是"再铺一层补边"——
	# 补边那版实测在地面与补层的交界处有一条可见的矩形接缝（两块画出来的色调对不上）。
	# 这张图是均匀的草土噪点（四边采样与中心同调、没有水洼裂缝这类大尺度地物），
	# 等比放大 26% 看不出差别，但只剩一次绘制、没有边界。
	var k := (WORLD.y + CAM_PAD * 2.0) / WORLD.y
	ground.scale = Vector2(k, k)
	ground.position = Vector2(-(WORLD.x * k - WORLD.x) * 0.5, -CAM_PAD)
	ground.z_index = -100
	add_child(ground)


# ---------------------------------------------------------------- 植被/碎石
func _build_decor() -> void:
	# 原来这里挂一个 Node2D 每帧重画 320 丛草 + 150 块石头，
	# 实测 4638 个 draw call / proc 33ms / 30fps。
	# 现在改成开场烘一张 2600x1700 的透明贴图，之后恒为 1 个 draw call。
	decor = Sprite2D.new()
	decor.name = "Decor"
	decor.centered = false
	decor.z_index = -90
	decor.visible = false
	add_child(decor)
	_bake_decor()


func _bake_decor() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(int(WORLD.x), int(WORLD.y))
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var layer := Node2D.new()
	layer.set_script(load("res://scripts/decor.gd"))
	vp.add_child(layer)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	if img != null and not img.is_empty():
		decor.texture = ImageTexture.create_from_image(img)
		decor.visible = true
		print("[DECOR] baked ", img.get_width(), "x", img.get_height())
	vp.queue_free()


# ---------------------------------------------------------------- 宴席
## 夜宴的"宴"必须在画面里。整层和植被一样烘成一张贴图（1 draw call），
## 只有火焰单独留给动态层 —— 火不跳，整桌就是静物写生。
func _build_banquet() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(int(WORLD.x), int(WORLD.y))
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var layer := Node2D.new()
	layer.set_script(load("res://scripts/banquet.gd"))
	vp.add_child(layer)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	if img != null and not img.is_empty():
		# z 压在植被之上、单位之下：道具不该挡住任何活物，
		# 主角已经有 z=60 兜底，这里再高就纯属找麻烦。
		var spr := Sprite2D.new()
		spr.name = "Banquet"
		spr.texture = ImageTexture.create_from_image(img)
		spr.centered = false
		spr.z_index = -85
		add_child(spr)
		print("[BANQUET] baked ", img.get_width(), "x", img.get_height(),
			" candles=", layer.candle_spots.size())
		_build_candles(layer.candle_spots)
	vp.queue_free()


func _build_candles(spots: Array) -> void:
	var flames := Node2D.new()
	flames.name = "CandleFlames"
	flames.set_script(load("res://scripts/candle_flames.gd"))
	flames.spots = spots.duplicate()
	add_child(flames)
	_candles = flames


## 场地烛火呼应：Boss 换阶段、砸地、冲锋命中时推一把火势；
## 火色跟着阶段偏（二阶段琥珀、狂暴赤红），玩家不看血条也能感到"场子变了"。
func _flare_candles(amount: float, col: Color) -> void:
	if _candles != null and is_instance_valid(_candles):
		_candles.flare(amount, col)


# ---------------------------------------------------------------- 光照
func _build_lights() -> void:
	# 环境光不再接近纯白：压成偏冷的月夜底色，让局部暖光（糖罐、主角提灯、Boss 熔糖）
	# 真的"亮起来"而不是在一片平光里加一点看不见的黄。
	# 读性底线：0.52 以下小兵原画会被暗部吃掉，冷色补到蓝通道 0.68 保住轮廓。
	ambient = CanvasModulate.new()
	ambient.name = "Ambient"
	ambient.color = Color(0.55, 0.63, 0.69)
	add_child(ambient)

	for i in 3:
		var p: Vector2 = [
			Vector2(WORLD.x * 0.5, WORLD.y * 0.30),
			Vector2(WORLD.x * 0.24, WORLD.y * 0.62),
			Vector2(WORLD.x * 0.76, WORLD.y * 0.68),
		][i]
		_add_vat(p, i)


func _add_vat(pos: Vector2, idx: int) -> void:
	var root := Node2D.new()
	root.name = "Vat%d" % idx
	root.position = pos
	add_child(root)

	# 光要“从罐口出来”。环境光压暗之后，灯的半径和能量反而要重新放大：
	# 之前 ambient≈0.92 时 0.85 能量基本被平光吞掉；现在 1.75 能量 + 2.25 半径
	# 才在冷地面上铺出一圈看得见的暖池，同时不至于把罐口糊成一块黄饼。
	var glow := Sprite2D.new()
	glow.texture = _radial_texture(Color(1.0, 0.62, 0.24, 1.0), Color(1.0, 0.62, 0.24, 0.0), 256)
	glow.scale = Vector2(1.30, 1.30)
	glow.position = Vector2(0, -58)
	glow.modulate = Color(1, 1, 1, 0.22)
	glow.z_index = -80
	root.add_child(glow)
	_vat_glows.append(glow)

	var lamp := PointLight2D.new()
	lamp.texture = glow.texture
	lamp.color = Color(1.0, 0.63, 0.33)
	lamp.energy = 1.40
	lamp.texture_scale = 2.15
	lamp.position = Vector2(0, -82)
	lamp.z_index = 1
	root.add_child(lamp)
	_vat_lamps.append(lamp)

	var body := Node2D.new()
	body.set_script(preload("res://scripts/vat_draw.gd"))
	# 罐体按 1:1 画是 180px 高，比英雄还高一截，压到 0.82 才和人是同一个量级
	body.scale = Vector2(0.82, 0.82)
	body.z_index = 0
	root.add_child(body)
	_vats.append(body)


func _radial_texture(inner: Color, outer: Color, size: int) -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, inner)
	g.set_color(1, outer)
	var t := GradientTexture2D.new()
	t.width = size
	t.height = size
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.99, 0.5)
	t.gradient = g
	return t


# ---------------------------------------------------------------- 单位
func _build_entities() -> void:
	entities = Node2D.new()
	entities.name = "Entities"
	entities.y_sort_enabled = true          # 前后遮挡：脚下 y 小的画在后面
	add_child(entities)

	var center := Vector2(WORLD.x * 0.5, WORLD.y * 0.56)

	hero = Unit.new()
	hero.setup("hero", 0)
	hero.position = center + Vector2(-90, 30)
	entities.add_child(hero)
	# 主角**不**抬 z_index。试过 z=60 永远画在最上面，结论是错的：
	# 它确实解决了"被石像吞掉"，但代价是主角会盖在石像身上，
	# 看起来像"飘在石像胸口"，整个空间关系崩掉。
	# 真正的做法是让挡路的东西变透明（Hades / Diablo 都是这么做的）：
	# 主角留在正常的 y_sort 层里，由 _update_occluders() 把遮住它的单位变虚。
	_add_hero_light(hero)

	boss = Unit.new()
	boss.setup("boss", 1)
	boss.position = center + Vector2(268, 96)
	entities.add_child(boss)
	_add_boss_light(boss)
	_attach_boss_ai()
	_boss_aura = BossAura.new()
	_boss_aura.name = "BossAura"
	boss.add_child(_boss_aura)
	_boss_aura.position = Vector2.ZERO

	# 五个小怪围成半弧：既要有包围感，又不能叠成一坨
	var spots := [
		Vector2(130, -110), Vector2(235, 30), Vector2(105, 150),
		Vector2(-30, -150), Vector2(-140, 95),
	]
	for s in spots:
		var c := Unit.new()
		c.setup("creep", 1)
		c.position = center + s
		entities.add_child(c)
		creeps.append(c)


# ---------------------------------------------------------------- Boss 行为
## --bossfx：把 Boss 与主角摆进同一画面、冻结 AI 与刷怪，按固定节拍逐招放特效。
## 只用于截图验收：正常游玩不会进这里，也不写存档。
func _setup_bossfx_demo() -> void:
	var center := Vector2(WORLD.x * 0.5, WORLD.y * 0.56)
	hero.position = center + Vector2(-70, 74)
	hero.face_to(1.0)
	boss.position = center + Vector2(120, 38)
	boss.face_to(-1.0)
	for c in creeps:
		if is_instance_valid(c):
			c.queue_free()
	creeps.clear()
	if arena != null:
		arena.active = false
	if boss_ai != null:
		boss_ai.set_process(false)
	_auto = false
	_joy = Vector2.ZERO
	if camera != null:
		camera.position = hero.position + Vector2(0, -30)
	_bossfx_t = 0.0
	_bossfx_i = 0
	print("[BOSSFX] demo armed hero=", hero.position, " boss=", boss.position)


func _bossfx_step(delta: float) -> void:
	_bossfx_t += delta
	if _bossfx_i >= 5:
		return
	var at: float = float([0.5, 2.0, 3.2, 4.6, 6.6][_bossfx_i])
	if _bossfx_t < at:
		return
	_bossfx_i += 1
	match _bossfx_i:
		1:
			BossFx.slam(self, boss.position + Vector2(-58, 36), 150.0, false)
			_flare_candles(0.50, Color(1.0, 0.68, 0.26))
			print("[BOSSFX] slam")
		2:
			BossFx.charge_hit(self, hero.position + Vector2(-8, 0), Vector2(-1, 0.18).normalized(), false)
			_flare_candles(0.28, Color(1.0, 0.66, 0.24))
			print("[BOSSFX] charge_hit")
		3:
			BossFx.charge_stop(self, boss.position + Vector2(-84, 30), Vector2(-1, 0.05), false)
			_flare_candles(0.20, Color(1.0, 0.66, 0.24))
			print("[BOSSFX] charge_stop")
		4:
			BossFx.phase_shift(self, boss.position)
			_set_boss_light(0.58, Color(1.0, 0.62, 0.30))
			_flare_candles(0.55, Color(1.0, 0.78, 0.36))
			if _boss_aura != null:
				_boss_aura.set_phase(1)
			if hud != null:
				hud.set_boss_phase2()
			print("[BOSSFX] phase_shift")
		5:
			BossFx.enrage(self, boss.position)
			_set_boss_light(0.78, Color(1.0, 0.32, 0.14))
			_flare_candles(1.0, Color(1.0, 0.34, 0.15))
			if _boss_aura != null:
				_boss_aura.set_phase(2)
			if hud != null:
				hud.set_boss_enraged()
			print("[BOSSFX] enrage")


## --p2probe：Boss 二阶段气场（BossAura）与冲锋残影的接线/回收断言。
## A 一阶段：气场关、冲锋不留残影 → B 血量过 62% 线走真实 AI 信号出二阶段气场 →
## C 二阶段冲锋每拍 1 尊 ADD 残影、计数增长、0.45s 内回收 →
## D 血量过 35% 线转狂暴：气场换赤红档，砸地会鼓动气场 →
## E 击杀 Boss：气场渐隐，active/visible 归零（不常驻、不泄漏）。
func _run_p2probe_demo() -> void:
	await get_tree().create_timer(0.35, true, false, true).timeout
	_setup_bossfx_demo()
	_invuln = 60.0
	await get_tree().create_timer(0.15, true, false, true).timeout
	var ok := true
	var aura: BossAura = _boss_aura
	if aura == null or boss == null or boss_ai == null:
		print("[P2PROBE] 缺 BossAura/Boss/BossAI -> FAIL")
		get_tree().quit()
		return

	# A. 一阶段
	var st_a: Dictionary = aura.state()
	var g0 := int(_bossfx_n["ghost"])
	var tr0 := int(_bossfx_n["trail"])
	_on_boss_dash_trail(boss.position + Vector2(46.0, 18.0), Vector2.LEFT)
	var st_a2: Dictionary = aura.state()
	var a_ok: bool = int(st_a["phase"]) == 0 and not bool(st_a["active"]) \
		and not bool(st_a["visible"]) and _p2_ghost_count() == 0 \
		and int(_bossfx_n["ghost"]) == g0 and int(_bossfx_n["trail"]) == tr0 + 1 \
		and float(st_a2["k"]) < 0.01
	ok = ok and a_ok
	print("[P2PROBE] A 一阶段 气场(phase=%d active=%s visible=%s) 残影=%d 计数+%d -> %s" % [
		int(st_a["phase"]), str(st_a["active"]), str(st_a["visible"]),
		_p2_ghost_count(), int(_bossfx_n["ghost"]) - g0, "PASS" if a_ok else "FAIL"])

	# B. 二阶段：血量压到 60%，让冻住的 BossAI 跑几帧发真实 phase2 信号
	boss.hp = boss.max_hp * 0.60
	await _p2_flip_ai()
	await get_tree().create_timer(0.80, true, false, true).timeout
	var st_b: Dictionary = aura.state()
	var dbg: Dictionary = debug_state()
	var b_ok: bool = boss_ai.is_phase2() and int(_bossfx_n["phase2"]) == 1 \
		and int(st_b["phase"]) == 1 and float(st_b["k"]) > 0.5 \
		and bool(st_b["active"]) and bool(st_b["visible"]) \
		and int(dbg["boss_aura"].get("phase", -1)) == 1
	ok = ok and b_ok
	print("[P2PROBE] B 二阶段 信号=%d phase%d k=%.2f active=%s visible=%s -> %s" % [
		int(_bossfx_n["phase2"]), int(st_b["phase"]), float(st_b["k"]),
		str(st_b["active"]), str(st_b["visible"]), "PASS" if b_ok else "FAIL"])

	# C. 二阶段冲锋：4 拍拖尾 → 4 尊 ADD 残影
	var g1 := int(_bossfx_n["ghost"])
	var tr1 := int(_bossfx_n["trail"])
	for i in 4:
		_on_boss_dash_trail(boss.position + Vector2(40.0 - float(i) * 42.0, 18.0), Vector2.LEFT)
	var live_g := _p2_ghost_count()
	var add_ok := _p2_ghost_add_ok()
	var st_c: Dictionary = aura.state()
	var c_ok: bool = int(_bossfx_n["ghost"]) == g1 + 4 and int(_bossfx_n["trail"]) == tr1 + 4 \
		and live_g == 4 and add_ok and float(st_c["surge"]) > 0.0
	ok = ok and c_ok
	print("[P2PROBE] C 二阶段残影 生成=%d ADD=%s 存活=%d surge=%.2f -> %s" % [
		int(_bossfx_n["ghost"]) - g1, str(add_ok), live_g, float(st_c["surge"]),
		"PASS" if c_ok else "FAIL"])
	await get_tree().create_timer(0.45, true, false, true).timeout
	var gone := _p2_ghost_count()
	var c2_ok: bool = gone == 0
	ok = ok and c2_ok
	print("[P2PROBE] C2 残影回收 存活=%d(期望 0) -> %s" % [gone, "PASS" if c2_ok else "FAIL"])

	# D. 狂暴：血量压到 30% → 真实 enraged 信号 → 气场换赤红档；砸地鼓动气场
	boss.hp = boss.max_hp * 0.30
	await _p2_flip_ai()
	await get_tree().create_timer(0.55, true, false, true).timeout
	var st_d: Dictionary = aura.state()
	var d_ok: bool = boss_ai.is_enraged() and int(_bossfx_n["enrage"]) == 1 \
		and int(st_d["phase"]) == 2 and float(st_d["k"]) > 0.5 \
		and bool(st_d["active"]) and bool(st_d["visible"])
	await get_tree().create_timer(0.85, true, false, true).timeout
	var s0 := float(aura.state()["surge"])
	_on_boss_strike("slam", boss.position + Vector2(520.0, 0.0), 120.0, 1.0)
	var s1 := float(aura.state()["surge"])
	d_ok = d_ok and int(_bossfx_n["slam"]) == 1 and s1 > s0 + 0.5 and s1 >= 1.0
	ok = ok and d_ok
	print("[P2PROBE] D 狂暴 phase%d k=%.2f active=%s 砸地 surge %.2f->%.2f -> %s" % [
		int(st_d["phase"]), float(st_d["k"]), str(st_d["active"]), s0, s1,
		"PASS" if d_ok else "FAIL"])

	# E. 击杀：气场渐隐收场，不常驻
	_on_kill(boss)
	var st_e0: Dictionary = aura.state()
	await get_tree().create_timer(1.30, true, false, true).timeout
	var st_e: Dictionary = aura.state()
	var e_ok: bool = boss.dead and int(st_e0["phase"]) == 0 and float(st_e0["k_to"]) == 0.0 \
		and not bool(st_e["active"]) and not bool(st_e["visible"]) and float(st_e["k"]) == 0.0
	ok = ok and e_ok
	print("[P2PROBE] E 击杀渐隐 phase%d k=%.2f active=%s visible=%s -> %s" % [
		int(st_e["phase"]), float(st_e["k"]), str(st_e["active"]), str(st_e["visible"]),
		"PASS" if e_ok else "FAIL"])
	print("[P2PROBE] 全部 -> ", "PASS" if ok else "FAIL")
	get_tree().quit()


## 让被冻结的 BossAI 跑 3 帧：只为按真实血量阈值发出 phase2 / enraged 信号。
func _p2_flip_ai() -> void:
	if boss_ai == null:
		return
	boss_ai.set_process(true)
	for i in 3:
		await get_tree().process_frame
	boss_ai.set_process(false)


## 残影节点：直接挂在 game 下、top_level、z_index=-3、ADD 混合的 Sprite2D（只有 charge_ghost 会这样建）。
func _p2_ghost_nodes() -> Array:
	var out: Array = []
	for ch in get_children():
		if ch is Sprite2D and ch.top_level and ch.z_index == -3 \
				and ch.material is CanvasItemMaterial \
				and (ch.material as CanvasItemMaterial).blend_mode == CanvasItemMaterial.BLEND_MODE_ADD:
			out.append(ch)
	return out


func _p2_ghost_count() -> int:
	return _p2_ghost_nodes().size()


func _p2_ghost_add_ok() -> bool:
	var nodes := _p2_ghost_nodes()
	if nodes.is_empty():
		return false
	for ch in nodes:
		var c: Color = ch.modulate
		if maxf(c.r, maxf(c.g, c.b)) < 1.4 or c.a <= 0.0:
			return false
	return true


## --p2demo：三档形态同画面演示，配合 --cap 定时截图目检。
##   0.35~0.90s  一阶段冲锋：只有尘与拖痕（无气场、无残影）
##   ~1.55s      二阶段：phase_shift 爆闪 + 琥珀气场常驻
##   2.65~3.26s  二阶段冲锋：每拍一尊 ADD 火影拖在身后
##   ~4.11s      狂暴：赤红气场 + 余烬更密
##   5.21~5.82s  狂暴冲锋：更红更亮的残影
##   ~6.54s      狂暴砸地：气场被鼓一下
func _run_p2demo() -> void:
	_invuln = 60.0
	await get_tree().create_timer(0.35, true, false, true).timeout
	if boss == null or boss_ai == null or _boss_aura == null:
		print("[P2DEMO] 缺 Boss/BossAI/BossAura")
		return
	var dir := Vector2.LEFT
	var base: Vector2 = boss.position + Vector2(36.0, 16.0)
	var p_end := base
	# 一阶段冲锋
	for i in 10:
		p_end = base - Vector2(float(i) * 34.0, float(i % 2) * 2.0)
		_on_boss_dash_trail(p_end, dir)
		await get_tree().create_timer(0.055, true, false, true).timeout
	_on_boss_dash_stop(p_end, dir)
	print("[P2DEMO] p1_charge trail=%d ghost=%d aura=%s" % [
		int(_bossfx_n["trail"]), int(_bossfx_n["ghost"]), str(_boss_aura.state())])
	await get_tree().create_timer(0.65, true, false, true).timeout
	# 二阶段（走真实信号）
	boss.hp = boss.max_hp * 0.60
	await _p2_flip_ai()
	print("[P2DEMO] phase2 signal=%d aura=%s" % [int(_bossfx_n["phase2"]), str(_boss_aura.state())])
	await get_tree().create_timer(1.10, true, false, true).timeout
	# 二阶段冲锋
	for i in 11:
		p_end = base - Vector2(float(i) * 34.0, float(i % 2) * 2.0)
		_on_boss_dash_trail(p_end, dir)
		await get_tree().create_timer(0.055, true, false, true).timeout
	_on_boss_dash_stop(p_end, dir)
	print("[P2DEMO] p2_charge trail=%d ghost=%d aura=%s" % [
		int(_bossfx_n["trail"]), int(_bossfx_n["ghost"]), str(_boss_aura.state())])
	await get_tree().create_timer(0.85, true, false, true).timeout
	# 狂暴（走真实信号）
	boss.hp = boss.max_hp * 0.30
	await _p2_flip_ai()
	print("[P2DEMO] enrage signal=%d aura=%s" % [int(_bossfx_n["enrage"]), str(_boss_aura.state())])
	await get_tree().create_timer(1.10, true, false, true).timeout
	# 狂暴冲锋
	for i in 11:
		p_end = base - Vector2(float(i) * 34.0, float(i % 2) * 2.0)
		_on_boss_dash_trail(p_end, dir)
		await get_tree().create_timer(0.055, true, false, true).timeout
	_on_boss_dash_stop(p_end, dir)
	print("[P2DEMO] rage_charge trail=%d ghost=%d aura=%s" % [
		int(_bossfx_n["trail"]), int(_bossfx_n["ghost"]), str(_boss_aura.state())])
	await get_tree().create_timer(0.72, true, false, true).timeout
	_on_boss_strike("slam", boss.position + Vector2(64.0, 34.0), 150.0, 1.0)
	print("[P2DEMO] rage_slam aura=%s" % str(_boss_aura.state()))


## --tgprobe：把场面推进狂暴红光状态，再左右并排放两档预警圈。
## 左边是旧版血红细线（普通档），右边是狂暴档（提亮琥珀金 + 加粗脉冲描边），
## 专门用来目检"红场里到底还看不看得清"。
func _setup_tgprobe() -> void:
	_setup_bossfx_demo()
	BossFx.enrage(self, boss.position)
	_set_boss_light(0.78, Color(1.0, 0.32, 0.14))
	_flare_candles(1.0, Color(1.0, 0.34, 0.15))
	if hud != null:
		hud.set_boss_enraged()
	_tgprobe_t = 0.0
	_tgprobe_i = 0
	print("[TGPROBE] armed")


func _tgprobe_step(delta: float) -> void:
	_tgprobe_t += delta
	if _tgprobe_i == 0 and _tgprobe_t >= 0.15:
		_tgprobe_i = 1
		var c := Vector2(WORLD.x * 0.5, WORLD.y * 0.56)
		Telegraph.warn(self, c + Vector2(-150, 46), 150.0, 1.6, "slam", Vector2.RIGHT)
		Telegraph.warn(self, c + Vector2(150, 46), 150.0, 1.6, "slam", Vector2.RIGHT,
			Color(1.0, 0.74, 0.36), true)
		print("[TGPROBE] spawned")


## --atkprobe / --atkdemo 的共用布置：清场、冻结 Boss 与刷怪，只留一个固定靶。
## 假人不进 creeps：不参与寻路/包围/分离，也不会被刷怪或索敌干扰。
func _setup_atk_demo() -> void:
	for c in creeps:
		if is_instance_valid(c):
			c.queue_free()
	creeps.clear()
	_wave_t = 9999.0
	if arena != null:
		arena.active = false
	if boss_ai != null:
		boss_ai.set_process(false)
	if boss != null and is_instance_valid(boss):
		# 把 Boss 挪出画面：石像体型太大，会把 240px 外的假人整个盖住
		boss.visible = false
		boss.position = hero.position + Vector2(4000, 0)
	_auto = false
	_joy = Vector2.ZERO
	_hint_stage = 6
	var center := Vector2(WORLD.x * 0.5, WORLD.y * 0.56)
	hero.position = center + Vector2(-90, 18)
	hero.face_to(1.0)
	if camera != null:
		camera.position = hero.position + Vector2(0, -30)
	_atk_dummy = Unit.new()
	_atk_dummy.setup("creep", 1)
	_atk_dummy.max_hp = 9999.0
	_atk_dummy.hp = 9999.0
	_atk_dummy.position = hero.position + Vector2(240, -6)
	entities.add_child(_atk_dummy)
	_atk_demo_t = 0.0
	_atk_demo_next = 1.5
	print("[ATK] setup dummy=", _atk_dummy.position, " hero=", hero.position)


func _demo_attack_dummy() -> void:
	if hero == null or hero.dead or _atk_dummy == null or not is_instance_valid(_atk_dummy):
		return
	# 走和 _attack_now 完全一样的出手顺序：面向 → 挥砍 → 弹道
	hero.face_to(_atk_dummy.position.x - hero.position.x)
	hero.swing(1.0)
	_fire(hero, _atk_dummy)


func _atk_demo_step(delta: float) -> void:
	_atk_demo_t += delta
	if _atk_demo_t < _atk_demo_next:
		return
	_atk_demo_next += 0.62
	_demo_attack_dummy()


## --atkprobe：三英雄普攻的动作/弹道/命中逐项断言。
## 每个英雄都检查：弹道正在飞（kind/颜色/位移）、出手动作（后收→前甩→前冲）、
## 命中（次数 +1、假人掉血 = atk_dmg）、打完后场上不剩弹道节点。
## --atkprobe：三英雄普攻的动作/弹道/命中逐项断言。
## 每个英雄都检查：弹道正在飞（kind/颜色/位移）、出手动作（后收→前甩→前冲）、
## 命中（次数 +1、假人掉血 = atk_dmg）、打完后场上不剩弹道节点。
func _run_atkprobe_demo() -> void:
	await get_tree().create_timer(0.35, true, false, true).timeout
	# 预热一发：第一次出弹会带着着色器/粒子首次编译的帧卡顿，不预热会把采样全打歪
	_apply_hero("sugar", false)
	await get_tree().process_frame
	_demo_attack_dummy()
	await get_tree().create_timer(0.9, true, false, true).timeout
	var ok := true
	for hid: String in Balance.HERO_ORDER:
		_apply_hero(hid, false)
		await get_tree().process_frame
		var hd: Dictionary = Balance.HEROES[hid]
		var want_kind: String = String(hd["proj_kind"])
		# 清掉上一轮可能残留的弹道
		for ch in get_children():
			if ch is Node2D and ch.get("_kind") != null:
				ch.queue_free()
		_atk_dummy.dead = false
		_atk_dummy.hp = 9999.0
		_atk_dummy.max_hp = 9999.0
		_atk_dummy.position = hero.position + Vector2(240, -6)
		_atk_dummy._bar.queue_redraw()
		hero.face_to(1.0)
		await get_tree().process_frame
		var hits0 := _hits
		_demo_attack_dummy()
		# 1) 弹道节点在 _fire 内同步挂上：同帧就能读到 kind/颜色/起点
		var pj: Node = null
		for ch in get_children():
			if ch is Node2D and ch.get("_kind") != null:
				pj = ch
				break
		var kind_got: String = String(pj.get("_kind")) if pj != null else "null"
		var p_ok: bool = pj != null and kind_got == want_kind
		var p0: Vector2 = pj.global_position if pj != null else Vector2.ZERO
		var pcol: Color = pj.get("_color") if pj != null else Color.BLACK
		var want_col: Color = hd["proj_color"]
		var c_ok: bool = pj != null and absf(pcol.r - want_col.r) + absf(pcol.g - want_col.g) + absf(pcol.b - want_col.b) < 0.03
		# 2) 出手动作：约 0.03s 还在后收（swing<0, lunge<0），约 0.09s 已前甩前冲
		await get_tree().create_timer(0.03, true, false, true).timeout
		var sw_back: float = hero._swing
		var lu_back: float = hero._lunge_px
		await get_tree().create_timer(0.06, true, false, true).timeout
		var sw_fwd: float = hero._swing
		var lu_fwd: float = hero._lunge_px
		var p_mid: Vector2 = pj.global_position if pj != null and is_instance_valid(pj) else Vector2.ZERO
		var moved: float = p0.distance_to(p_mid) if (p0 != Vector2.ZERO and p_mid != Vector2.ZERO) else 0.0
		var anim_ok: bool = sw_back < -0.03 and lu_back < -0.5 \
			and sw_fwd > 0.08 and lu_fwd > 1.5
		# 3) 命中：最多等 1.2s；伤害 = 当前 atk_dmg()
		var wt := 0.0
		while _hits == hits0 and wt < 1.2:
			await get_tree().process_frame
			wt += get_process_delta_time()
		var dmg := atk_dmg()
		var loss := 9999.0 - _atk_dummy.hp
		var hit_ok: bool = _hits == hits0 + 1 and absf(loss - dmg) < 0.05
		await get_tree().create_timer(0.32, true, false, true).timeout
		var live := 0
		for ch in get_children():
			if ch is Node2D and ch.get("_kind") != null:
				live += 1
		var clean_ok: bool = live == 0
		var pass_ok: bool = p_ok and c_ok and anim_ok and moved > 15.0 and hit_ok and clean_ok
		ok = ok and pass_ok
		print("[ATKPROBE] %-7s kind=%s/%s col=%s anim(swing=%.2f->%.2f lunge=%.1f->%.1f) moved=%.0fpx hit=%d loss=%.1f=%.1f clean=%d -> %s" % [
			hid, kind_got, want_kind,
			"ok" if c_ok else "bad", sw_back, sw_fwd, lu_back, lu_fwd,
			moved, _hits - hits0, loss, dmg, live, "PASS" if pass_ok else "FAIL"])
	print("[ATKPROBE] 三英雄普攻动作+弹道+命中 -> ", "PASS" if ok else "FAIL")


## --fxprobe：高波次同屏特效预算自测。
## A 低负载不减粒 → B 过软线只削不跳 → C 过硬线普通特效跳过、step/ring/nova 也让位 →
## C2 优先级（技能/Boss）到硬线也不消失、只缩到最少粒子 →
## D 定时回收后计数归零（不泄漏）→ E 14 只小兵围一圈用 nova→stone 真实清场，
## 校验击杀结算完整、峰值不越硬线、飘字不超上限。
func _run_fxprobe_demo() -> void:
	await get_tree().create_timer(0.35, true, false, true).timeout
	for c in creeps:
		if is_instance_valid(c):
			c.queue_free()
	creeps.clear()
	_wave_t = 9999.0
	if arena != null:
		arena.active = false
	if boss_ai != null:
		boss_ai.set_process(false)
	if boss != null and is_instance_valid(boss):
		boss.visible = false
		boss.position = hero.position + Vector2(4000, 0)
	_auto = false
	_joy = Vector2.ZERO
	_hint_stage = 6
	_invuln = 60.0
	await get_tree().create_timer(0.15, true, false, true).timeout
	Fx.reset_stats()
	DmgText.reset_stats()
	var ok := true
	var hp := hero.position + Vector2(0, -40)

	# A. 低负载：粒子数保持原值，不削不跳
	var emit_before := int(Fx.stats()["live_emit"])
	Fx.burst(self, hp, Color(1.0, 0.8, 0.4), 16, 200.0)
	Fx.ring(self, hp, Color(1.0, 0.8, 0.4), 80.0, 0.30)
	Fx.spark(self, hp, Vector2.RIGHT, Color(1.0, 0.9, 0.6))
	var st_a: Dictionary = Fx.stats()
	var amounts_a := _fx_emitter_amounts()
	var a_ok: bool = int(st_a["live_emit"]) - emit_before == 2 \
		and int(st_a["skipped"]) == 0 and int(st_a["thinned"]) == 0 \
		and amounts_a.has(16) and amounts_a.has(12)
	ok = ok and a_ok
	print("[FXPROBE] A 低负载 emit+%d amounts=%s skip=%d thin=%d -> %s" % [
		int(st_a["live_emit"]) - emit_before, str(amounts_a), int(st_a["skipped"]),
		int(st_a["thinned"]), "PASS" if a_ok else "FAIL"])

	# B. 软线：填到软线后，再发 16 粒 → 只剩 9 粒（16*0.55=8.8）
	var fill_n := 0
	while int(Fx.stats()["live_emit"]) < Fx.SOFT_PARTICLES and fill_n < 80:
		Fx.burst(self, hp, Color(1.0, 0.7, 0.3), 10, 120.0)
		fill_n += 1
	var th0 := int(Fx.stats()["thinned"])
	var sk0 := int(Fx.stats()["skipped"])
	Fx.burst(self, hp, Color(1.0, 0.7, 0.3), 16, 120.0)
	var st_b: Dictionary = Fx.stats()
	var amounts_b := _fx_emitter_amounts()
	var want_thin := maxi(4, int(round(16.0 * 0.55)))
	var b_ok: bool = int(st_b["thinned"]) == th0 + 1 and int(st_b["skipped"]) == sk0 \
		and amounts_b.has(want_thin)
	ok = ok and b_ok
	print("[FXPROBE] B 软线削粒 emit=%d/%d thin=%d->%d 末发=%s 期望=%d -> %s" % [
		int(st_b["live_emit"]), Fx.SOFT_PARTICLES, th0, int(st_b["thinned"]),
		str(amounts_b), want_thin, "PASS" if b_ok else "FAIL"])

	# C. 硬线：继续灌到 36 个发射器，后续普通发全部跳过；step/drop/ring/nova 也让位
	for i in 60:
		Fx.burst(self, hp, Color(1.0, 0.6, 0.3), 12, 120.0)
	var st_c: Dictionary = Fx.stats()
	var sk_c := int(st_c["skipped"])
	var emit_c := int(st_c["live_emit"])
	var peak_c := int(st_c["peak_emit"])
	var drop_ok: bool = Fx.drop()
	var sk_d := int(Fx.stats()["skipped"])
	Fx.step(self, hero.position, 20.0)
	Fx.ring(self, hp, Color(1, 0.8, 0.4), 60.0, 0.3)
	Fx.nova(self, hp, Color(1, 0.8, 0.4), 100.0)
	var st_c2: Dictionary = Fx.stats()
	var c_ok: bool = emit_c <= Fx.HARD_PARTICLES and sk_c > sk0 \
		and peak_c <= Fx.HARD_PARTICLES and drop_ok and int(st_c2["skipped"]) == sk_d + 3 \
		and _fx_gpu_count() == int(st_c2["live_emit"])
	ok = ok and c_ok
	print("[FXPROBE] C 硬线限量 emit=%d/%d peak=%d skip=%d 三件跳过=%d drop=%s gpu=%d -> %s" % [
		emit_c, Fx.HARD_PARTICLES, peak_c, sk_c, int(st_c2["skipped"]) - sk_d,
		str(drop_ok), _fx_gpu_count(), "PASS" if c_ok else "FAIL"])

	# C2. 优先级（技能/Boss）：到硬线也不消失，只缩到一半粒子
	var emit_p0 := int(Fx.stats()["live_emit"])
	var sk_p0 := int(Fx.stats()["skipped"])
	Fx.burst(self, hp, Color(1.0, 0.5, 0.2), 22, 300.0, true)
	var st_p: Dictionary = Fx.stats()
	var amounts_p := _fx_emitter_amounts()
	var p_ok: bool = int(st_p["skipped"]) == sk_p0 and int(st_p["live_emit"]) == emit_p0 + 1 \
		and int(st_p["live_emit"]) <= Fx.HARD_PARTICLES_PRIO \
		and amounts_p.has(maxi(4, int(round(22.0 * 0.5))))
	ok = ok and p_ok
	print("[FXPROBE] C2 优先级 emit=%d<=%d 末发=%s -> %s" % [
		int(st_p["live_emit"]), Fx.HARD_PARTICLES_PRIO, str(amounts_p),
		"PASS" if p_ok else "FAIL"])

	# D. 回收：等自动释放全部走完，live 计数必须归零（不泄漏）
	await get_tree().create_timer(1.35, true, false, true).timeout
	var st_d: Dictionary = Fx.stats()
	var d_ok: bool = int(st_d["live_nodes"]) == 0 and int(st_d["live_emit"]) == 0
	ok = ok and d_ok
	print("[FXPROBE] D 回收归零 live_nodes=%d live_emit=%d spawned=%d -> %s" % [
		int(st_d["live_nodes"]), int(st_d["live_emit"]), int(st_d["spawned"]),
		"PASS" if d_ok else "FAIL"])

	# E. 真实清场：14 只小兵围一圈，nova（挂霜）→ stone（脆裂清场）
	var center: Vector2 = hero.position
	hero.facing = 1.0
	# 静态站位：全部落在 stone 落点（hero + 46）半径 132 内，保证 14 只全被清掉
	var offs := [
		Vector2(24, -66), Vector2(90, -58), Vector2(128, -14), Vector2(126, 36),
		Vector2(74, 62), Vector2(20, 60), Vector2(-34, 48), Vector2(-62, 14),
		Vector2(-58, -34), Vector2(-18, -58), Vector2(58, -30), Vector2(66, 22),
		Vector2(8, 6), Vector2(34, 36),
	]
	for i in offs.size():
		var c2 := Unit.new()
		c2.setup("brute" if i % 5 == 0 else "creep", 1)
		c2.max_hp = 100.0
		c2.hp = 100.0
		c2.position = center + offs[i]
		entities.add_child(c2)
		creeps.append(c2)
	var kills0 := _kills
	_cd["nova"] = 0.0
	_cast_skill("nova")
	await get_tree().create_timer(0.30, true, false, true).timeout
	_cd["stone"] = 0.0
	_cast_skill("stone")
	var samp_t := 0.0
	var max_dt_live := 0
	while samp_t < 1.1:
		await get_tree().process_frame
		samp_t += get_process_delta_time()
		max_dt_live = maxi(max_dt_live, int(DmgText.stats()["live"]))
	await get_tree().create_timer(0.25, true, false, true).timeout
	var st_e: Dictionary = Fx.stats()
	var killed := _kills - kills0
	var e_ok: bool = killed >= 13 and int(st_e["peak_emit"]) <= Fx.HARD_PARTICLES_PRIO \
		and int(st_e["peak_nodes"]) <= Fx.HARD_NODES + Fx.PRIO_NODE_SLACK \
		and max_dt_live <= DmgText.MAX_LIVE + 4
	ok = ok and e_ok
	print("[FXPROBE] E 14 怪清场 kills=%d peak_emit=%d<=%d peak_nodes=%d<=%d dmgtext_max=%d/%d skip=%d thin=%d -> %s" % [
		killed, int(st_e["peak_emit"]), Fx.HARD_PARTICLES_PRIO,
		int(st_e["peak_nodes"]), Fx.HARD_NODES + Fx.PRIO_NODE_SLACK,
		max_dt_live, DmgText.MAX_LIVE + 4, int(st_e["skipped"]), int(st_e["thinned"]),
		"PASS" if e_ok else "FAIL"])
	print("[FXPROBE] 全部 -> ", "PASS" if ok else "FAIL")
	get_tree().quit()


func _fx_emitter_amounts() -> Array:
	var out: Array = []
	for ch in get_children():
		if ch is GPUParticles2D:
			out.append(int(ch.amount))
	return out


func _fx_gpu_count() -> int:
	var n := 0
	for ch in get_children():
		if ch is GPUParticles2D:
			n += 1
	return n


func _attach_boss_ai() -> void:
	if boss == null or not ResourceLoader.exists("res://scripts/boss_ai.gd"):
		return
	boss_ai = BossAI.new()
	boss.add_child(boss_ai)
	boss_ai.setup(boss, hero)
	boss_ai.telegraph.connect(_on_boss_telegraph)
	boss_ai.strike.connect(_on_boss_strike)
	boss_ai.enraged.connect(_on_boss_enraged)
	boss_ai.phase2.connect(_on_boss_phase2)
	boss_ai.dash_trail.connect(_on_boss_dash_trail)
	boss_ai.dash_stop.connect(_on_boss_dash_stop)


func _on_boss_telegraph(kind: String, pos: Vector2, radius: float, dur: float,
		dir: Vector2) -> void:
	# 前摇圈是"能不能躲开"的唯一信息来源，必须先出来。
	# 狂暴阶段 Boss 特效、烛火全是赤红，同色细线在第三档以后同屏单位多、
	# 遮挡重时会糊进背景；狂暴时提亮成琥珀金并加粗脉冲描边，把明度差拉开。
	var urgent := boss_ai != null and boss_ai.is_enraged()
	var tint := Color(1.0, 0.32, 0.18)
	if urgent:
		tint = Color(1.0, 0.74, 0.36)
	Telegraph.warn(self, pos, radius, dur, kind, dir, tint, urgent)


func _on_boss_strike(kind: String, pos: Vector2, radius: float, dmg: float) -> void:
	var enraged := boss_ai != null and boss_ai.is_enraged()
	if _boss_aura != null:
		_boss_aura.surge(1.15 if kind == "slam" else 0.75)
	if kind == "slam":
		# 石像的砸地不再是"主角焦糖陨石的放大版"：震波、地裂、飞石、尘环、余火
		# 全部走 BossFx 专属一套，和主角的焦糖金技能在体量和形变上彻底分开。
		BossFx.slam(self, pos, radius, enraged)
		_flare_candles(0.75 if enraged else 0.50, Color(1.0, 0.68, 0.26))
		_bossfx_n["slam"] = int(_bossfx_n["slam"]) + 1
	else:
		var dir := boss_ai.dash_dir() if boss_ai != null else Vector2.RIGHT
		BossFx.charge_hit(self, pos, dir, enraged)
		_flare_candles(0.36 if enraged else 0.28, Color(1.0, 0.66, 0.24))
		_bossfx_n["charge_hit"] = int(_bossfx_n["charge_hit"]) + 1

	_shake = maxf(_shake, 1.0 if kind == "slam" else 0.7)
	var reach := radius + float(hero.def["hurt_r"]) * 0.5
	if hero.position.distance_to(pos) <= reach:
		if kind == "charge":
			hero.knock(hero.position - pos, 30.0)
		_damage_hero(dmg, pos)
		# 砸地这一下顿帧最重：它是全场唯一"来不及躲就只能吃"的招式，
		# 停顿让玩家清楚意识到"我刚刚结结实实挨了一记"
		if kind == "slam":
			hitstop(0.07)
		elif kind == "charge":
			hitstop(0.045)


func _on_boss_dash_trail(pos: Vector2, dir: Vector2) -> void:
	var er := boss_ai != null and boss_ai.is_enraged()
	var p2 := boss_ai != null and boss_ai.is_phase2()
	# 二阶段起冲锋沿路留 ADD 残影（一阶段只有尘）：阶段差异在冲锋途中也一眼可辨
	var ghosts: int = BossFx.charge_trail(self, pos, dir, er, boss, p2)
	_bossfx_n["trail"] = int(_bossfx_n["trail"]) + 1
	if ghosts > 0:
		_bossfx_n["ghost"] = int(_bossfx_n["ghost"]) + ghosts
	if p2 and _boss_aura != null:
		_boss_aura.surge(0.45)


func _on_boss_dash_stop(pos: Vector2, dir: Vector2) -> void:
	var er := boss_ai != null and boss_ai.is_enraged()
	BossFx.charge_stop(self, pos, dir, er)
	if _boss_aura != null:
		_boss_aura.surge(0.9 if er else 0.6)
	_flare_candles(0.26 if er else 0.20, Color(1.0, 0.66, 0.24))
	_bossfx_n["charge_stop"] = int(_bossfx_n["charge_stop"]) + 1
	_shake = maxf(_shake, 0.38)


func _on_boss_phase2() -> void:
	# 二阶段只是"冲锋变成两段"这种读不出来的变化，必须靠声画点明
	BossFx.phase_shift(self, boss.position)
	_bossfx_n["phase2"] = int(_bossfx_n["phase2"]) + 1
	_set_boss_light(0.58, Color(1.0, 0.62, 0.30))
	if _boss_aura != null:
		_boss_aura.set_phase(1)
	_flare_candles(0.55, Color(1.0, 0.78, 0.36))
	_shake = maxf(_shake, 0.85)
	Sfx.play("stone", -6.0, 0.85)
	Sfx.vibrate(130)
	if hud != null:
		hud.set_boss_phase2()
		hud.show_banner("石像 · 第二形态")


func _on_boss_enraged() -> void:
	BossFx.enrage(self, boss.position)
	_bossfx_n["enrage"] = int(_bossfx_n["enrage"]) + 1
	_set_boss_light(0.78, Color(1.0, 0.32, 0.14))
	if _boss_aura != null:
		_boss_aura.set_phase(2)
	_flare_candles(1.0, Color(1.0, 0.34, 0.15))
	_shake = maxf(_shake, 1.3)
	if hud != null:
		hud.feedback_hit(Color(1.0, 0.30, 0.20), 0.72)
		hud.set_boss_enraged()
		hud.show_banner("石像狂暴了")
	Sfx.play("roar", -2.0)
	Sfx.vibrate(220)


func _add_hero_light(u: Unit) -> void:
	# 主角单独给一盏暖光：让"我在哪"一眼可辨，也给披风边缘一点轮廓光。
	# 半径要盖住脚下 + 身前一小圈（约 480px），刚好在冷色地面上切出一个"提灯圈"。
	var l := PointLight2D.new()
	l.texture = _radial_texture(Color(1, 0.86, 0.68, 1.0), Color(1, 0.86, 0.68, 0.0), 256)
	l.color = Color(1.0, 0.84, 0.62)
	l.energy = 0.58
	l.texture_scale = 1.75
	l.position = Vector2(0, -42)
	u.add_child(l)
	_hero_light = l


func _add_boss_light(u: Unit) -> void:
	# Boss 自身带一盏熔糖色点光：胸口像一块烧红的炭，把周围地面和靠近的主角
	# 染上一层橙。阶段变化只改能量/颜色，不换节点——多一盏灯多一份 draw。
	var l := PointLight2D.new()
	l.texture = _radial_texture(Color(1.0, 0.56, 0.28, 1.0), Color(1.0, 0.56, 0.28, 0.0), 256)
	l.color = _boss_light_col
	l.energy = _boss_light_base
	l.texture_scale = 2.3
	l.position = Vector2(0, -116)
	u.add_child(l)
	_boss_light = l


## 灯不是死数：罐火/提灯像呼吸一样轻微起伏（两条不整除的正弦），Boss 熔糖光随阶段加码。
## 只在 _process 里写 energy，不动节点结构，也不会每帧触发重绘。
func _update_lights(delta: float) -> void:
	_light_t += delta
	for i in _vat_lamps.size():
		var k := 0.90 + 0.08 * sin(_light_t * 4.7 + float(i) * 2.1) \
			+ 0.045 * sin(_light_t * 9.3 + float(i) * 3.7)
		_vat_lamps[i].energy = 1.40 * k
		if i < _vat_glows.size():
			_vat_glows[i].modulate.a = 0.20 + 0.055 * k
	if _hero_light != null and is_instance_valid(_hero_light):
		_hero_light.energy = 0.58 * (0.94 + 0.06 * sin(_light_t * 5.1) + 0.03 * sin(_light_t * 11.0))
	if _boss_light != null and is_instance_valid(_boss_light):
		var bk := 0.90 + 0.10 * sin(_light_t * 6.3) + 0.05 * sin(_light_t * 14.7)
		_boss_light.energy = _boss_light_base * bk
		_boss_light.color = _boss_light_col


func _set_boss_light(base: float, col: Color) -> void:
	_boss_light_base = base
	_boss_light_col = col
	if _boss_light != null and is_instance_valid(_boss_light):
		_boss_light.color = col


# ---------------------------------------------------------------- 相机
func _build_camera() -> void:
	camera = Camera2D.new()
	camera.name = "Cam"
	# 边界往外让 CAM_PAD：夹在场地线上时，主角贴边就会被顶到屏幕边缘、
	# 钻进顶部血条或右下技能键底下。让出去的这圈由 ground_pad 补地面。
	camera.limit_left = int(-CAM_PAD)
	camera.limit_top = int(-CAM_PAD)
	camera.limit_right = int(WORLD.x + CAM_PAD)
	camera.limit_bottom = int(WORLD.y + CAM_PAD)
	camera.zoom = Vector2(1.28, 1.28)
	camera.position = hero.position + Vector2(0, -30)
	add_child(camera)
	camera.make_current()


# ---------------------------------------------------------------- 氛围
func _build_atmosphere() -> void:
	# 世界后期层放在 HUD(10) 之下、场景(0) 之上：
	# 对比度/辉光/暗角只作用在战场上，不把血条和按钮一起压暗。
	var layer := CanvasLayer.new()
	layer.name = "Atmosphere"
	layer.layer = 5
	add_child(layer)

	# 先让引擎把此前画好的世界拷进 back buffer，后面的调色矩形才读得到画面
	var copy := BackBufferCopy.new()
	copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	layer.add_child(copy)

	var grade := ColorRect.new()
	grade.name = "Grade"
	grade.color = Color(1, 1, 1, 1)
	grade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grade.set_anchors_preset(Control.PRESET_FULL_RECT)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/grade.gdshader")
	grade.material = mat
	layer.add_child(grade)
	_grade_mat = mat


## 全屏后期暗角对齐安全区：刘海横屏时可用画面偏在一侧，
## 暗角要跟着安全区居中收角，不能拿整块屏硬拉成居中。
func _sync_grade_safe_area() -> void:
	if _grade_mat == null or hud == null or not is_instance_valid(hud):
		return
	var uv: Vector4 = hud.safe_insets_uv()
	if uv != _grade_safe_uv:
		_grade_safe_uv = uv
		_grade_mat.set_shader_parameter("safe_insets", uv)
		print("[GRADE] safe_insets=", uv)


# ---------------------------------------------------------------- HUD / 触屏
func _build_arena() -> void:
	# 场地危害：糖泉。不接管战斗，只负责"地面会咬人"这件事。
	arena = Arena.new()
	arena.name = "Arena"
	arena.world = Rect2(Vector2.ZERO, WORLD)
	arena.setup(Rect2(Vector2.ZERO, WORLD), hero)
	arena.hazard.connect(_on_geyser)
	add_child(arena)
	print("[ARENA] geyser on")


func _on_geyser(pos: Vector2, radius: float, dmg: float) -> void:
	_shake = maxf(_shake, 0.55)
	Sfx.play_var("geyser", -9.0, 0.06)
	# 判定用椭圆：地面是压扁透视的，用正圆判会让"看起来已经出来"的位置照样挨打
	var d := hero.position - pos
	var flat := Vector2(d.x, d.y / 0.55)
	if flat.length() <= radius + float(hero.def["hurt_r"]) * 0.4 and _invuln <= 0.0:
		_damage_hero(dmg, pos)
		hero.knock(hero.position - pos, 18.0)


func _build_hud() -> void:
	hud = Hud.new()
	add_child(hud)
	hud.move_dir.connect(func(v: Vector2) -> void: _joy = v)
	hud.skill_pressed.connect(_on_skill_pressed)
	hud.pause_pressed.connect(func() -> void: _set_user_paused(true))
	hud.resume_pressed.connect(func() -> void: _set_user_paused(false))
	hud.hero_pick.connect(_preview_hero)
	hud.start_pressed.connect(_start_from_menu)


func _on_skill_pressed(idx: int) -> void:
	match idx:
		0:
			_attack_now()
		1:
			_cast_skill("nova")
		2:
			_cast_skill("shield")
		3:
			_cast_skill("stone")


func _attack_now() -> void:
	if hero.dead or _atk_cd > 0.0:
		return
	var tgt := _nearest_enemy(hero.position, atk_range() * 1.15)
	if tgt == null:
		return
	_atk_cd = atk_cd()
	hero.face_to(tgt.position.x - hero.position.x)
	# 拉弓 → 甩出去：普攻是全场最高频的动作，没有这一段就是"站着发光"
	hero.swing(1.0)
	_fire(hero, tgt)


func _cast_skill(kind: String) -> void:
	if hero.dead or float(_cd[kind]) > 0.0:
		return
	var s: Dictionary = Balance.SKILLS[kind]
	var cd_base := float(s["cd"])
	if kind == "stone":
		cd_base *= _hero_mul("stone_cd_mul")
	_cd[kind] = cd_base
	var dir := Vector2(hero.facing, 0.0)
	# 施法也要有身体动作：先往后沉一下再前送，配合 SkillFx 的 0.2s 前摇
	hero.swing(0.85)
	SkillFx.cast(self, kind, hero.position, dir, s["color"])
	_shake = maxf(_shake, 0.55 if kind != "shield" else 0.25)
	# 蓄力音跟着前摇走；落石的实际撞击声在 _aoe 里补，才和判定同帧
	Sfx.play("nova" if kind == "nova" else ("stone" if kind == "stone" else "shield"), -3.0)

	if kind == "shield":
		_shield_t = float(s["dur"]) * _hero_mul("shield_dur_mul")
		return

	# 连携②「糖霜护佑」：护盾还挂着时放 nova，范围放大 + 护盾续时。
	# 判定放在前摇之前——按下的那一刻护盾在就是在，不因 0.2s 后护盾恰好到期而失效。
	var guard := false
	var radius := float(s["radius"])
	if kind == "nova" and _shield_t > 0.0:
		guard = true
		radius *= float(Balance.COMBO["guard_radius_mul"])
		_shield_t += float(Balance.COMBO["guard_shield_add"])
		DmgText.label(self, hero.position + Vector2(0, -float(hero.def["height"]) - 34.0),
			"糖霜护佑", Color(0.62, 1.0, 0.90))

	# 判定跟着表现走：特效 0.20s 前摇之后才炸，伤害也在这里才结算。
	# 如果判定和特效同时发生，玩家会觉得"圈还没到我就掉血了"。
	await get_tree().create_timer(float(s["pre"])).timeout
	if not is_inside_tree() or hero.dead:
		return
	var center := hero.position
	if kind == "stone":
		center += Vector2(hero.facing * 46.0, 0.0)
	var shattered := _aoe(center, radius, float(s["dmg"]), s["color"], kind)
	# 落石是大招，命中时顿一下才有"砸进去"的分量；
	# 脆裂连携额外再顿一拍——糖壳碎开的瞬间值得让玩家看清。
	if kind == "stone":
		hitstop(0.055 if shattered == 0 else 0.10)


func _sugar_dur() -> float:
	return float(Balance.COMBO["sugar_dur"]) * _hero_mul("sugar_dur_mul")


## 范围结算。kind 决定这一招和糖霜标记的关系：
##   nova  → 给命中目标挂糖霜（不额外增伤）
##   stone → 命中已挂糖霜的目标触发「焦糖脆裂」：伤害 ×1.75 + 溅射 + 提示
## 返回触发脆裂的目标数（供验收与顿帧使用）。
func _aoe(center: Vector2, radius: float, dmg: float, color: Color, kind: String = "") -> int:
	var shatters := 0
	var shatter_pos := Vector2.ZERO
	var has_shatter := false
	# 用副本遍历：_on_kill 会 creeps.erase(u)，边遍历边删会让后面的目标被跳过——
	# 表现为 AOE 一次清 14 只只结算 7 只（漏掉的没糖、没死亡特效、还留在数组里）
	for c: Unit in creeps.duplicate():
		if c.dead:
			continue
		if c.position.distance_to(center) <= radius + float(c.def["hurt_r"]) * 0.6:
			var hit_dmg := dmg
			var do_shatter := false
			if kind == "stone" and c.consume_sugar():
				do_shatter = true
				hit_dmg *= float(Balance.COMBO["shatter_mul"])
				shatters += 1
			elif kind == "nova":
				c.sugarcoat(_sugar_dur())
			var killed := c.take_hit(hit_dmg)
			c.knock(c.position - center, 14.0)
			DmgText.pop(self, c.position + Vector2(0, -float(c.def["height"]) * 1.05), int(hit_dmg), do_shatter)
			if do_shatter and not has_shatter:
				# 一整次 stone 只放一次爆裂和提示：6 个目标各放一次会把画面
				# 叠成 6 层发光环 + 6 个重叠的"焦糖脆裂"，反而看不清发生了什么。
				shatter_pos = c.position
				has_shatter = true
			if killed:
				_on_kill(c)
	if boss != null and is_instance_valid(boss) and not boss.dead:
		if boss.position.distance_to(center) <= radius + float(boss.def["hurt_r"]) * 0.6:
			var hit_dmg := dmg
			var do_shatter := false
			if kind == "stone" and boss.consume_sugar():
				do_shatter = true
				hit_dmg *= float(Balance.COMBO["shatter_mul"])
				shatters += 1
			elif kind == "nova":
				boss.sugarcoat(_sugar_dur())
			var kb := boss.take_hit(hit_dmg)
			DmgText.pop(self, boss.position + Vector2(0, -float(boss.def["height"]) * 0.95), int(hit_dmg), do_shatter)
			if do_shatter and not has_shatter:
				shatter_pos = boss.position
				has_shatter = true
			if kb:
				_on_kill(boss)
	if has_shatter:
		_combo_shatter(shatter_pos, color)
	return shatters


## 焦糖脆裂：糖壳崩开的爆裂特效 + 连携提示 + 音效。
## 伤害已经在 _aoe 里结算，这里只负责"让这一下读起来不一样"。
func _combo_shatter(pos: Vector2, color: Color) -> void:
	SkillFx.shatter(self, pos, color)
	DmgText.label(self, pos + Vector2(0, -46.0), "焦糖脆裂", Color(1.0, 0.78, 0.36))
	Sfx.play("shatter", -2.0, 0.92)


func _on_kill(u: Unit) -> void:
	var top := u.position + Vector2(0, -float(u.def["height"]) * 0.42)
	Fx.burst(self, top, Color(1.0, 0.60, 0.26), 26, 330.0)
	Fx.ring(self, u.position, Color(1.0, 0.66, 0.30), 88.0, 0.46)
	creeps.erase(u)
	_kills += 1
	# Boss 是全场最大的糖矿：不靠它，玩家很难在 18 颗的罐子前凑出装备钱。
	# 精英兵给 2 颗——它血厚、打得疼，值这个价，也让"先清精英"成为一个主动选择。
	_candy += Balance.CANDY_BOSS if u == boss else (
		Balance.CANDY_BRUTE if u.kind == "brute" else Balance.CANDY_CREEP)
	Sfx.play_var("kill", -10.0, 0.10)
	u.die()
	if u == boss:
		# Boss 不销毁：留尸体当"已击杀"的地标
		if _boss_aura != null:
			_boss_aura.stop()
		u.modulate = Color(0.55, 0.50, 0.48, 1.0)
		_shake = 1.4
		if hud != null:
			hud.show_banner("腐沼石像 · 已击败  +%d 糖" % Balance.CANDY_BOSS)
		return
	# 小兵：先倒地停一拍，让人看清"是倒下的"，再淡出回收
	var t := u.create_tween()
	t.tween_interval(0.50)
	t.tween_property(u, "modulate:a", 0.0, 0.38)
	t.tween_callback(u.queue_free)


# ---------------------------------------------------------------- 英雄受伤
func _damage_hero(amount: float, from: Vector2) -> void:
	if hero.dead or _invuln > 0.0:
		return
	var dmg := amount
	if _shield_t > 0.0:
		dmg *= (1.0 - clampf(_hero_mul("shield_cut"), 0.0, 0.9))
	var killed := hero.take_hit(dmg)
	hero.knock(hero.position - from, 9.0)
	DmgText.pop(self, hero.position + Vector2(0, -float(hero.def["height"]) * 1.02),
		int(dmg), false, Color(1.0, 0.42, 0.32))
	Sfx.play_var("hurt", -5.0, 0.05)
	if hud != null:
		hud.feedback_hit()
	if killed:
		hero.die()
		# 不再整体压暗：倒地这个动作本身就是"死了"的信号，
		# 再叠一层 38% 透明度只会让人觉得"模型丢了"
		Fx.burst(self, hero.position + Vector2(0, -40), Color(0.9, 0.3, 0.2), 24, 300.0, true)
		_joy = Vector2.ZERO
		_hero_vel = Vector2.ZERO
		_revives = maxi(0, _revives - 1)
		Sfx.vibrate(90)
		hitstop(0.11)
		if _revives > 0:
			_dead_t = Balance.RESPAWN
		else:
			# 糖心耗尽 = 这局结束。不给无限复活，倒地的分量才立得住
			_finish(false)


func _revive() -> void:
	hero.rise()
	hero.hp = hero.max_hp * 0.6
	hero.modulate = Color(1, 1, 1, 1)
	hero.position = Vector2(WORLD.x * 0.5, WORLD.y * 0.56) + Vector2(-90, 30)
	_invuln = 1.2
	Fx.ring(self, hero.position, Color(0.55, 0.95, 0.55), 96.0, 0.5, true)
	Fx.burst(self, hero.position + Vector2(0, -40), Color(0.6, 1.0, 0.6), 18, 200.0, true)
	Sfx.play("shield", -10.0, 1.15)


# ---------------------------------------------------------------- 刷怪
func _spawn_wave() -> void:
	var cap := mini(Balance.ALIVE_CAP_BASE + Balance.TIER_CAP_STEP * (_tier - 1),
		Balance.ALIVE_CAP_MAX)
	var alive := 0
	var brutes := 0
	for c in creeps:
		if not c.dead:
			alive += 1
			if c.kind == "brute":
				brutes += 1
	if alive >= cap:
		return
	# 精英兵同时最多 3 只。不限的话到第 5 波会围出一整圈紫色，
	# 画面糊成一坨，玩家既看不见自己也看不出该先打谁——
	# 精英的意义是"少数几个优先目标"，多了就等于全是杂兵。
	var elite_cap := 3
	var n := randi_range(2, 3) + int(floor(float(_tier - 1) * 0.5))
	n = mini(n, cap - alive)
	for i in n:
		# 精英兵的出现概率随档位爬升，但永远留一部分普通兵：
		# 全场都是精英等于没有精英，节奏也没了。
		var kind := "creep"
		var elite := _tier >= Balance.ELITE_FROM_TIER and brutes < elite_cap \
			and randf() < elite_chance()
		if elite:
			kind = "brute"
			brutes += 1
		elif randf() < Balance.SPITTER_CHANCE:
			kind = "spitter"
		var c := Unit.new()
		c.setup(kind, 1)
		# 血量和伤害按档位滚雪球，但成长是线性的：
		# 指数成长到第 4 档玩家就会觉得"突然打不动"，那是数值暴力不是难度
		var grow := 1.0 + Balance.TIER_HP_STEP * float(_tier - 1)
		c.max_hp = float(Balance.HP[kind]) * grow
		c.hp = c.max_hp
		var a := randf() * TAU
		# 刷怪半径从 520~700 收到 330~470。
		# 这不是难度调整，是**经济结构**的修正：糖的产出一度被"跑过去"的时间
		# 完全吃掉，装备把 DPS 提高 2.4 倍，通关只快了 12%（实测 0 件 1:33 / 6 件 1:45）。
		# 怪刷在身边之后，"清得快"才等于"糖来得快"，买装备才可能回本。
		# 同时保留最小半径：怪不能贴脸生成，那是偷袭不是刷怪。
		var r := randf_range(330.0, 470.0)
		var p := hero.position + Vector2(cos(a), sin(a) * 0.62) * r
		p.x = clampf(p.x, 90.0, WORLD.x - 90.0)
		p.y = clampf(p.y, 90.0, WORLD.y - 90.0)
		c.position = p
		entities.add_child(c)
		creeps.append(c)
		if elite:
			Fx.burst(self, p + Vector2(0, -40), Color(0.82, 0.54, 1.0), 14, 190.0)
		else:
			Fx.burst(self, p, Color(0.50, 0.72, 0.32), 9, 150.0)


func elite_chance() -> float:
	var k := _tier - Balance.ELITE_FROM_TIER
	return minf(Balance.ELITE_CHANCE + Balance.ELITE_CHANCE_STEP * float(k),
		Balance.ELITE_CHANCE_MAX)


# ---------------------------------------------------------------- 主循环
## 应用切后台（手机息屏 / 切 App）或窗口失焦（桌面切走）时暂停整棵树。
## 关键：必须冻结，而不是"继续跑但不画"——否则回来那一刻糖心已经掉光、
## 计时跳过好几档、怪堆在脸上，玩家只会觉得游戏崩了。
## 音频单独走 Sfx.set_bg_paused（它自己是 PROCESS_MODE_ALWAYS，不受 tree.paused 管）。
func _notification(what: int) -> void:
	# 不用 _ready 里缓存的标志：窗口事件可能在 _ready 之前就到，
	# 那时缓存还是默认值，会把验收局误冻住。运行时直接判断最稳。
	if DisplayServer.get_name() == "headless" or not OS.get_cmdline_user_args().is_empty():
		return
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_set_bg_paused(true)
	elif what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_WM_WINDOW_FOCUS_IN:
		_set_bg_paused(false)


## --lifecyclecheck：自测切后台暂停 + 静音持久化两条新链路。
## 跑完把静音偏好恢复原值，免得验收把玩家的真实设置改掉。
func _selfcheck_lifecycle() -> void:
	var had := FileAccess.file_exists("user://settings.cfg")
	var orig := Sfx.muted
	print("[LIFECYCLE_CHECK] 初始 muted=", orig, " 有存档=", had)
	Sfx.set_muted(true)
	Sfx.set_muted(false)
	var cfg := ConfigFile.new()
	var ok := cfg.load("user://settings.cfg") == OK
	var persisted: bool = bool(cfg.get_value("audio", "muted", true))
	print("[LIFECYCLE_CHECK] 写入读回 load_ok=", ok, " muted_false=", (not persisted))
	_set_bg_paused(true)
	print("[LIFECYCLE_CHECK] 暂停 tree.paused=", get_tree().paused,
		" sfx.bg=", Sfx._bg_paused, " guard=", _resume_guard)
	_set_bg_paused(false)
	print("[LIFECYCLE_CHECK] 恢复 tree.paused=", get_tree().paused,
		" sfx.bg=", Sfx._bg_paused, " guard=", _resume_guard)
	if orig:
		Sfx.set_muted(true)
	elif not had:
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://settings.cfg"))
	# BGM 快速重开：结算淡出被慢动作拖长时，新一局不能永久静音。
	# 异步跑，不阻塞 _ready；用真实时间等待淡入完成。
	_selfcheck_bgm_restart()


## 自测"结算淡出未结束就重开"这条时序：曾经导致新一局永久静音。
## 注意先等底噪真的开播：12s 长音是首帧后异步合成的，合成期间 `start_bgm()`
## 会直接返回（stream 还是占位），这时去量音量只会量到开场淡入的半路值，
## 属于"测试测的是合成速度"，不是这条 bug。
func _selfcheck_bgm_restart() -> void:
	var mus: AudioStreamPlayer = Sfx.get("_mus")
	var waited := 0.0
	while (mus == null or not mus.playing) and waited < 6.0:
		await get_tree().create_timer(0.1, true, false, true).timeout
		waited += 0.1
	if mus == null or not mus.playing:
		print("[BGM_RESTART_CHECK] playing=false -> FAIL (底噪 6s 内没起来)")
		return
	Sfx.stop_bgm(0.5)
	await get_tree().create_timer(0.1, true, false, true).timeout
	Sfx.start_bgm()
	# 淡入是 1.5s；轮询到"真的 audible"为止，别卡一个固定时刻——
	# 帧率一抖，固定 1.4s 就会在 -40dB 的线上来回跳，测出假失败。
	var t := 0.0
	while mus.volume_db <= -40.0 and t < 2.5:
		await get_tree().create_timer(0.1, true, false, true).timeout
		t += 0.1
	var ok := mus.playing and mus.volume_db > -40.0
	print("[BGM_RESTART_CHECK] playing=", mus.playing,
		" vol=", snappedf(mus.volume_db, 1), " -> ", "PASS" if ok else "FAIL")


func _set_bg_paused(v: bool) -> void:
	if v == _bg_suspended:
		return
	_bg_suspended = v
	_apply_pause()
	print("[LIFECYCLE] bg_paused=", v, " user=", _user_paused)


## 手动暂停（右上角暂停键 / 暂停遮罩）。
## 和切后台是两条独立开关：任何一条生效就冻住整棵树，两条都松开才真的继续。
## 不能合成一个 bool —— 否则"暂停着切出去、回来就自动继续了"，
## 或者"切后台时按了暂停、回前台反而解冻"，两种都很难查。
func _set_user_paused(v: bool) -> void:
	if v == _user_paused:
		return
	if v and _result != 0:
		return                      # 已经结算了就别再暂停：结算卡才是当下要处理的东西
	_user_paused = v
	_apply_pause()
	if hud != null:
		hud.set_paused_ui(v)
	print("[LIFECYCLE] user_paused=", v)


func _apply_pause() -> void:
	# 选人界面也冻结整棵树（BossAI/竞技场/单位都各自 _process，只拦 game 自己拦不住）；
	# 但底噪仍要播，所以只有真·暂停才 set_bg_paused。
	var p := _bg_suspended or _user_paused or _in_menu
	get_tree().paused = p
	Sfx.set_bg_paused(_bg_suspended or _user_paused)
	if p and hud != null:
		# 冻住的瞬间就把手指状态清掉：切后台时系统不一定补 touch-up，
		# 留着摇杆方向，回来解冻后角色会自己一直走。
		hud.release_all_touches()
	if not p:
		# 解冻标记：下一帧丢弃冻结期间攒下的大 delta，
		# 否则一次 _process 就把几秒的伤害/刷怪/计时全结算掉。
		_resume_guard = true


func _process(delta: float) -> void:
	_sync_grade_safe_area()
	if _in_menu:
		# 选人界面：场子先摆着当背景，但时间/刷怪/伤害一律不走
		return
	if hero == null:
		return
	if _resume_guard:
		_resume_guard = false
		return
	_tick_hitstop()

	# 局内时间与难度档位：结算之后就不再推进，
	# 否则慢动作那 1.5 秒会把"用时"和档位继续往上算，结算数字是错的。
	if _result == 0:
		_elapsed += delta
		var want_tier := mini(1 + int(_elapsed / Balance.TIER_EVERY), Balance.TIER_MAX)
		if want_tier > _tier:
			_tier = want_tier
			_on_tier_up()

	# 计时器
	for k: String in _cd.keys():
		if float(_cd[k]) > 0.0:
			_cd[k] = maxf(0.0, float(_cd[k]) - delta)
	_atk_cd = maxf(0.0, _atk_cd - delta)
	if not hero.dead and hero.hp < hero.max_hp:
		hero.hp = minf(hero.max_hp, hero.hp + hero_regen() * delta)
	_shield_t = maxf(0.0, _shield_t - delta)
	_invuln = maxf(0.0, _invuln - delta)

	if _die_demo > 0.0:
		_die_demo -= delta
		if _die_demo <= 0.0 and not hero.dead:
			_damage_hero(99999.0, hero.position + Vector2(140.0, 20.0))

	if _win_demo > 0.0:
		_win_demo -= delta
		if _win_demo <= 0.0 and _result == 0:
			_vat_fill = 1.0
			_finish(true)
	if _lose_demo > 0.0:
		_lose_demo -= delta
		if _lose_demo <= 0.0 and _result == 0 and not hero.dead:
			_damage_hero(99999.0, hero.position + Vector2(140.0, 20.0))
	if _restart_demo > 0.0:
		# 慢动作期间 delta 是缩小的，所以这个倒计时用真实时间才准
		_restart_demo -= delta / maxf(Engine.time_scale, 0.01)
		if _restart_demo <= 0.0 and hud != null:
			print("[RESTART] 场景重开，time_scale 复位前=", Engine.time_scale)
			hud._restart()

	if _shield_demo:
		_shield_t0 += delta
		# 1.0s 起盾：0.18s 前摇之后球壳才成型，1.3s 左右是最"满"的一帧
		if _shield_t0 >= 1.0 and _shield_t0 - delta < 1.0:
			_cd["shield"] = 0.0
			_cast_skill("shield")
			print("[SHIELDDEMO] 起盾")

	if _combo_demo:
		_combo_t += delta
		# 1.0s：nova 挂霜；2.4s：stone 脆裂（间隔够长，截图能分开看两个阶段）
		if _combo_t >= 1.0 and _combo_t - delta < 1.0:
			_cd["nova"] = 0.0
			_cast_skill("nova")
		if _combo_t >= 2.4 and _combo_t - delta < 2.4:
			_cd["stone"] = 0.0
			_cast_skill("stone")
			print("[COMBO] stone 释放，糖霜目标应触发脆裂")
	if _bossfx_demo:
		_bossfx_step(delta)
	if _tgprobe_demo:
		_tgprobe_step(delta)
	if _atkdemo:
		_atk_demo_step(delta)
	if _bot:
		_bot_step(delta)
	elif _auto:
		_auto_t -= delta
		if _auto_t <= 0.0:
			_auto_t = 1.15
			_auto_i = (_auto_i + 1) % 4
			_on_skill_pressed(_auto_i)
		# --walk：喂一个绕圈的虚拟摇杆，让主角自己走起来。
		# 只为了截图/动图验收——静态画面看不出"有没有走路"，必须让它真的走。
		if _walk:
			_auto_clock += delta
			_joy = Vector2(cos(_auto_clock * 0.7), sin(_auto_clock * 0.7)) * 0.9
		else:
			# 其余演示模式喂"朝最近敌人"的摇杆，而不是直接改坐标：
			# 走的是玩家真正会走的那条代码路径，截出来的画面才有代表性。
			var chase := _nearest_enemy(hero.position, 900.0)
			_joy = Vector2.ZERO
			if chase != null:
				var dv := chase.position - hero.position
				if dv.length() > atk_range() * 0.8:
					_joy = dv.normalized()

	_vat_step(delta)

	# 刷怪
	if _result == 0 and not _bossfx_demo and not _tgprobe_demo \
			and not _p2demo and not _p2probe_demo:
		_wave_t -= delta
		if _wave_t <= 0.0:
			# 刷怪间隔从 4.6 收到 3.6。这是为了让"输出"真正影响"糖的产出"：
			# 实测糖的瓶颈原本是跑图距离，不是 DPS，于是买装备纯属负收益
			# （0 件 1:44 通关，买 2 件反而输）。怪变密之后，清得快的玩家
			# 才有资格在同一片区域里连续吃到糖，装备才可能回本。
			_wave_t = 3.6 - 0.22 * float(_tier - 1)
			_spawn_wave()

	if hero.dead:
		if _result == 0:
			_dead_t -= delta
			if _dead_t <= 0.0:
				_revive()
	elif _result == 0 and not _fxprobe_demo and not _p2demo and not _p2probe_demo:
		_hero_step(delta)
		_creep_step(delta)

	# 特效预算探针要静态靶：不推挤、不追击，位置和数量才可控
	if not _fxprobe_demo and not _p2demo and not _p2probe_demo:
		_separate()
	_update_occluders()
	_update_lights(delta)

	# 相机软跟随
	camera.position = camera.position.lerp(hero.position + Vector2(0, -30), 1.0 - pow(0.001, delta))
	# 震屏叠在跟随之后：否则下一帧的 lerp 会把它吃掉
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - delta * 4.2)
		var s := _shake * _shake
		camera.position += Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * s * 16.0
	_sync_hud()
	_update_arrow()
	_update_hints()


func _hero_step(delta: float) -> void:
	if _bossfx_demo or _tgprobe_demo or _atkprobe_demo or _atkdemo or _fxprobe_demo \
			or _p2demo or _p2probe_demo:
		return
	# 摇杆一推，就完全交给玩家：不再自动贴脸（手游里"和我抢方向"是最难受的）
	# 移动要有惯性。以前是 position += 摇杆 * 速度，零加速零减速，
	# 结果角色像被鼠标拖着走的贴图，看不出"在走路"。
	# 现在：推杆 0.12s 到全速，松手 0.1s 滑停，转向也跟着速度走。
	var want_vel: Vector2 = _joy * hero_speed()
	if _joy.length() > 0.06:
		_hero_vel = _hero_vel.lerp(want_vel, clampf(delta * 9.0, 0.0, 1.0))
	else:
		_hero_vel = _hero_vel.lerp(Vector2.ZERO, clampf(delta * 11.0, 0.0, 1.0))
	if _hero_vel.length() > 2.0:
		hero.position += _hero_vel * delta
		hero.face_to(_hero_vel.x)
		hero.position.x = clampf(hero.position.x, 40.0, WORLD.x - 40.0)
		hero.position.y = clampf(hero.position.y, 40.0, WORLD.y - 40.0)
		return

	# 没推杆：只负责"够得着就打"，不再自己走过去。
	# 之前会自动贴脸，实测副作用很严重——主角会自己飘到糖罐旁边，
	# 在玩家完全没有决策的情况下把糖存满，一局 40 秒就自动赢了。
	# 走位是玩家唯一的主动权，不能替ta做决定。
	var tgt := _nearest_enemy(hero.position, atk_range())
	if tgt == null:
		return
	hero.face_to(tgt.position.x - hero.position.x)
	if _atk_cd <= 0.0:
		_atk_cd = atk_cd()
		hero.swing(1.0)
		_fire(hero, tgt)


## 把"挡在主角身前的单位"变虚，让主角永远可见。
## 为什么不是把主角抬到最上层：那样主角会盖在石像身上，
## 读起来是"飘在怪物胸口"，空间关系直接崩掉。
## 让障碍让开，是唯一同时保住"看得见"和"有前后关系"的做法。
func _update_occluders() -> void:
	if hero == null or hero.dead:
		for c in creeps:
			if is_instance_valid(c):
				c.set_ghost(false)
		if boss != null and is_instance_valid(boss):
			boss.set_ghost(false)
		return
	var hr: float = float(hero.def["push_r"])
	for c in creeps:
		if not is_instance_valid(c):
			continue
		c.set_ghost(false if c.dead else _occludes(c, hr))
	if boss != null and is_instance_valid(boss):
		boss.set_ghost(false if boss.dead else _occludes(boss, hr))


func _occludes(u: Unit, hr: float) -> bool:
	var dy: float = u.position.y - hero.position.y
	var uh: float = float(u.def["height"])
	# 大体型（石像/精英）的身体向上盖得远：哪怕脚底和主角同排、甚至略靠后，
	# 上半身也会把主角整张盖住。原来 dy<=4 一律不虚，导致被一圈怪围住时
	# 正前方那只同排的大怪实心挡着，主角彻底消失。
	# 小兵维持 4px 门槛，避免旁边路过的杂兵莫名其妙变半透明。
	var big := u.kind == "boss" or u.kind == "brute"
	var dy_min: float = -14.0 if big else 4.0
	if dy <= dy_min or dy > uh * 1.10:
		return false
	return absf(u.position.x - hero.position.x) < float(u.def["push_r"]) * 0.85 + hr * 0.55


func _creep_step(delta: float) -> void:
	# 小怪朝"自己那一侧的包围位"走，进入近战距离就砍
	# 目标点不是英雄脚下，而是"从英雄指向自己"的方向上退 58px —— 五个小怪才会散成一圈
	for c in creeps:
		if c.dead:
			continue
		var ap: Dictionary = Balance.ENEMY_ATK.get(c.kind, Balance.ENEMY_ATK["creep"])
		var reach := float(ap["range"])
		var away := c.position - hero.position
		if away.length() < 1.0:
			away = Vector2.RIGHT
		# 投手：不贴身，站在射程的 62% 处往外扔。
		# 走位逻辑和近战反着来——太近了要退，太远了才进，
		# 所以它会在"你够不到它、它够得到你"的那一圈来回拉扯。
		if c.kind == "spitter":
			var want := reach * 0.62
			var hold := hero.position + away.normalized() * want
			c.face_to(hero.position.x - c.position.x)
			var dd2 := c.position.distance_to(hero.position)
			var drift := absf(dd2 - want)
			if drift > 22.0:
				var cv2: Vector2 = c.get_meta("vel", Vector2.ZERO)
				var wdir: Vector2 = (hold - c.position).normalized()
				cv2 = cv2.lerp(wdir * float(Balance.SPEED[c.kind]), clampf(delta * 5.2, 0.0, 1.0))
				c.set_meta("vel", cv2)
				c.position += cv2 * delta
			c.set_meta("atk", float(c.get_meta("atk", 0.0)) - delta)
			if float(c.get_meta("atk")) <= 0.0 and dd2 <= reach:
				c.set_meta("atk", float(ap["cd"]))
				c.swing(0.72)
				_spit(c, float(ap["dmg"]) * (1.0 + 0.12 * float(_tier - 1)))
			continue
		var hold := hero.position + away.normalized() * 72.0
		c.face_to(hero.position.x - c.position.x)
		var dd := c.position.distance_to(hero.position)
		if c.position.distance_to(hold) > 5.0 and dd > reach:
			# 走速度而不是 move_toward：直接改位置等于零转向半径，
			# 每一帧都在硬拐，看起来就是"贴图沿折线滑行"。
			var cv: Vector2 = c.get_meta("vel", Vector2.ZERO)
			var want_dir: Vector2 = (hold - c.position).normalized()
			cv = cv.lerp(want_dir * float(Balance.SPEED[c.kind]), clampf(delta * 6.5, 0.0, 1.0))
			c.set_meta("vel", cv)
			c.position += cv * delta
		else:
			c.set_meta("atk", float(c.get_meta("atk", 0.0)) - delta)
			if float(c.get_meta("atk")) <= 0.0 and dd <= reach:
				c.set_meta("atk", float(ap["cd"]))
				c.swing(0.65)
				_damage_hero(float(ap["dmg"]) * (1.0 + 0.12 * float(_tier - 1)), c.position)


## 投手的一次投掷。
## 关键设计：弹道是**定点的**（打你当时站的位置），不是追踪弹。
## 只有这样"走位躲糖球"才成立——追踪弹会让玩家觉得"反正躲不掉"，
## 那远程兵就退化成"每隔两秒强制掉血"，反而更糟。
func _spit(src: Unit, dmg: float) -> void:
	var from := src.position + Vector2(0, -def_height(src) * 0.72)
	var to := hero.position + Vector2(0, -def_height(hero) * 0.45)
	Sfx.play_var("spit", -19.0, 0.10)
	if _proj != null:
		var p = _proj.spawn(self, {
			"from": from,
			"to": to,
			"speed": 380.0,
			"color": Color(0.40, 0.94, 0.96),
			"glow": Color(0.70, 1.0, 1.0),
			"radius": 7.2,
			"trail": 0.0,
			"arc": 26.0,
			"kind": "glob",
		})
		if p != null and p.has_signal("impacted"):
			p.impacted.connect(func(pos: Vector2, _t: Node) -> void:
				# 落点判定：玩家走开了就不受伤。这就是"可躲"的实现。
				if hero.dead or _invuln > 0.0:
					return
				if hero.position.distance_to(pos) <= 34.0:
					_damage_hero(dmg, pos))
		return
	Fx.burst(self, to, Color(0.40, 0.94, 0.96), 8, 160.0)


func _vat_step(delta: float) -> void:
	# 走到糖罐边上就自动存糖：不要求精确点击，手机上"点一下"永远是错的交互
	if hero.dead or _candy <= 0 or _result != 0:
		return
	for v in _vats:
		if not is_instance_valid(v):
			continue
		if hero.position.distance_to(v.global_position) > VAT_RANGE:
			continue
		_dep_t -= delta
		if _dep_t <= 0.0:
			_dep_t = 0.20
			_candy -= 1
			_vat_fill = minf(1.0, _vat_fill + 1.0 / float(Balance.VAT_CAP))
			Fx.pickup(self, hero.position + Vector2(0, -24), Color(1.0, 0.74, 0.30))
			Sfx.play_var("deposit", -12.0, 0.10)
			for vv in _vats:
				if is_instance_valid(vv):
					vv.set("fill", _vat_fill)
					vv.queue_redraw()
			if _vat_fill >= 1.0 and _result == 0:
				_won = true
				_shake = 1.0
				Fx.ring(self, hero.position, Color(1.0, 0.78, 0.32), 260.0, 0.8, true)
				_finish(true)
		break


# ---------------------------------------------------------------- 收尾
func _on_tier_up() -> void:
	# 涨档要有明确的"加压"信号：屏幕轻震 + 一条横幅 + 一声闷响。
	# 不做提示的话，玩家只会觉得"怎么突然打不动了"，而不会意识到是自己拖太久了。
	_shake = maxf(_shake, 0.35)
	Fx.ring(self, hero.position, Color(1.0, 0.46, 0.30), 320.0, 0.7, true)
	Sfx.play("stone", -14.0, 0.72)
	if hud != null:
		hud.show_banner("糖潮上涌 · 第 %d 波" % _tier)


func _rect_in(rc: Rect2, sz: Vector2) -> bool:
	return rc.position.x >= -0.01 and rc.position.y >= -0.01 \
		and rc.end.x <= sz.x + 0.01 and rc.end.y <= sz.y + 0.01


## --heroprobe：选人界面 + 技能图鉴的几何/交互断言。
## 全部走真实入口 hud._press()，不直接改字段，这样测到的就是玩家点下去的那条路。
func _run_heroprobe_demo() -> void:
	await get_tree().create_timer(0.6, true, false, true).timeout
	var ok := true
	var w0: float = hud._w
	var h0: float = hud._h

	# A. 菜单几何：三张卡在界内、互不重叠；按钮不互相压
	var specs := [
		["16:9", Vector2(1280, 720)],
		["4:3", Vector2(1280, 960)],
		["16:10", Vector2(1280, 800)],
		["21:9", Vector2(1866, 720)],
		["小窗", Vector2(960, 540)],
	]
	for sp: Array in specs:
		var nm := String(sp[0])
		var sz: Vector2 = sp[1]
		hud._layout_size(sz)
		var cards_ok: bool = hud._menu_cards.size() == 3
		if cards_ok:
			for i in 3:
				var rc: Rect2 = hud._menu_cards[i]
				if not _rect_in(rc, sz):
					cards_ok = false
				if i > 0 and rc.intersects(hud._menu_cards[i - 1]):
					cards_ok = false
		var btn_ok: bool = _rect_in(hud._menu_start_btn, sz) and _rect_in(hud._menu_codex_btn, sz) \
			and not hud._menu_start_btn.intersects(hud._menu_codex_btn)
		var cdx_ok: bool = _rect_in(hud._codex_panel, sz) and _rect_in(hud._codex_close_btn, sz)
		var not_overlap_cards: bool = not hud._menu_start_btn.intersects(hud._menu_cards[0]) if cards_ok else false
		var row_ok: bool = cards_ok and btn_ok and cdx_ok and not_overlap_cards
		if not row_ok:
			ok = false
		print("[HEROPROBE] 布局 ", nm, " ", int(sz.x), "x", int(sz.y), " 卡=",
			hud._menu_cards[0].size if cards_ok else Vector2.ZERO, " 卡区Ok=", cards_ok,
			" 按钮Ok=", btn_ok, " 图鉴Ok=", cdx_ok, " -> ", "PASS" if row_ok else "FAIL")

	# B. 安全区：左侧刘海 56u 时整组卡与按钮都在安全区内
	hud._layout_size(Vector2(1600, 720))
	hud._pad_l = 56.0
	hud._layout_menu()
	var left_ok: bool = hud._menu_cards[0].position.x >= 56.0 - 0.01 \
		and hud._menu_start_btn.position.x >= 56.0 - 0.01 \
		and hud._codex_panel.position.x >= 56.0 - 0.01
	var right_ok: bool = hud._menu_cards[2].end.x <= 1600.0 + 0.01
	var safe_ok: bool = left_ok and right_ok
	if not safe_ok:
		ok = false
	print("[HEROPROBE] 刘海 56u 左缘=", snappedf(hud._menu_cards[0].position.x, 0.1),
		" 面板左=", snappedf(hud._codex_panel.position.x, 0.1),
		" -> ", "PASS" if safe_ok else "FAIL")
	hud._pad_l = 0.0
	hud._layout_size(Vector2(w0, h0))

	# C. 三位英雄：点卡 → 预览（立绘/光环/数值都换）
	var tex_names := {"sugar": "hero_sugar.png", "caramel": "hero_caramel.png", "toffee": "hero_toffee.png"}
	var seen_stats := {}
	for i in 3:
		var id := String(Balance.HERO_ORDER[i])
		hud._press(-1, hud._menu_cards[i].get_center())
		await get_tree().process_frame
		var hd: Dictionary = Balance.HEROES[id]
		var tex_ok: bool = hero._sprite.texture != null \
			and hero._sprite.texture.resource_path.ends_with(String(tex_names[id]))
		var hp_ok: bool = absf(hero.max_hp - Balance.HP["hero"] * float(hd["hp_mul"])) < 0.11
		var spd_ok: bool = absf(hero_speed() - Balance.SPEED["hero"] * float(hd["speed_mul"])) < 0.01
		var atk_ok: bool = absf(atk_dmg() - Balance.HERO_ATK_DMG * float(hd["atk_mul"])) < 0.01
		var cd_ok: bool = absf(atk_cd() - Balance.HERO_ATK_CD * float(hd["atk_cd_mul"])) < 0.001
		var rng_ok: bool = absf(atk_range() - Balance.HERO_ATK_RANGE * float(hd["range_mul"])) < 0.01
		var sel_ok: bool = hero_id == id and hud._menu_sel == id and hud._hero_id == id and _in_menu
		var hp_full: bool = absf(hero.hp - hero.max_hp) < 0.01
		var row_ok: bool = tex_ok and hp_ok and spd_ok and atk_ok and cd_ok and rng_ok and sel_ok and hp_full
		if not row_ok:
			ok = false
		seen_stats[id] = [snappedf(hero.max_hp, 0.1), snappedf(hero_speed(), 0.1), snappedf(atk_dmg(), 0.1)]
		print("[HEROPROBE] 点卡 ", id, " 立绘=", tex_ok, " 血=", snappedf(hero.max_hp, 0.1),
			" 速=", snappedf(hero_speed(), 0.1), " 攻=", snappedf(atk_dmg(), 0.1),
			" 间隔=", snappedf(atk_cd(), 0.001), " 射程=", snappedf(atk_range(), 0.1),
			" -> ", "PASS" if row_ok else "FAIL")
	var distinct_ok: bool = seen_stats["sugar"] != seen_stats["caramel"] \
		and seen_stats["sugar"] != seen_stats["toffee"] \
		and seen_stats["caramel"] != seen_stats["toffee"]
	var sugar_mods_ok: bool = absf(_hero_mul("sugar_dur_mul") - 1.0) < 0.001
	# 糖霜时长倍率：切回 sugar 检查 _sugar_dur() == 6.5
	hud._press(-1, hud._menu_cards[0].get_center())
	await get_tree().process_frame
	sugar_mods_ok = sugar_mods_ok and absf(_sugar_dur() - 6.5) < 0.001 \
		and absf(_hero_mul("hp_mul") - 1.0) < 0.001
	var diff_ok: bool = distinct_ok and sugar_mods_ok
	if not diff_ok:
		ok = false
	print("[HEROPROBE] 三英雄数值有差异=", distinct_ok, " sugar糖霜时长=", snappedf(_sugar_dur(), 0.01),
		" -> ", "PASS" if diff_ok else "FAIL")

	# D. 图鉴：点开、点「知道了」关掉；开着时点外面不会误触开始
	hud._press(-1, hud._menu_codex_btn.get_center())
	await get_tree().process_frame
	var c_open: bool = hud._codex_open
	hud._press(-1, hud._codex_close_btn.get_center())
	await get_tree().process_frame
	var c_closed: bool = not hud._codex_open
	hud._press(-1, hud._menu_codex_btn.get_center())
	await get_tree().process_frame
	hud._press(-1, hud._menu_cards[1].get_center())
	await get_tree().process_frame
	var c_blocks: bool = hud._codex_open and _in_menu and hud._menu_sel == "sugar" and hero_id == "sugar"
	hud._press(-1, hud._codex_close_btn.get_center())
	await get_tree().process_frame
	var cdx_row: bool = c_open and c_closed and c_blocks and not hud._codex_open
	if not cdx_row:
		ok = false
	print("[HEROPROBE] 图鉴 开=", c_open, " 关=", c_closed, " 吞点击=", c_blocks,
		" -> ", "PASS" if cdx_row else "FAIL")

	# E. 开始守夜：选了 caramel → 点开始 → 菜单关、时间走、存档偏好落盘
	hud._press(-1, hud._menu_cards[1].get_center())
	await get_tree().process_frame
	var want_id := "caramel"
	hud._press(-1, hud._menu_start_btn.get_center())
	await get_tree().process_frame
	var started: bool = not _in_menu and not hud._menu_open and hero_id == want_id
	var hud_game_ok: bool = not hud._paused_ui and hud._result == 0
	await get_tree().create_timer(0.6, true, false, true).timeout
	var time_ok: bool = _elapsed > 0.3
	var start_ok: bool = started and hud_game_ok and time_ok
	if not start_ok:
		ok = false
	print("[HEROPROBE] 开始 菜单关=", started, " elapsed=", snappedf(_elapsed, 0.01),
		" -> ", "PASS" if start_ok else "FAIL")

	# F. 暂停页里的「查看招式说明」：暂停 → 开图鉴 → 关图鉴仍在暂停 → 点别处恢复
	_set_user_paused(true)
	await get_tree().create_timer(0.15, true, false, true).timeout
	hud._press(-1, hud._pause_codex_btn.get_center())
	await get_tree().create_timer(0.08, true, false, true).timeout
	var p_open: bool = get_tree().paused and hud._codex_open
	var pe0 := _elapsed
	hud._press(-1, hud._codex_close_btn.get_center())
	await get_tree().create_timer(0.2, true, false, true).timeout
	var p_still: bool = get_tree().paused and not hud._codex_open and absf(_elapsed - pe0) < 0.001
	hud._press(-1, Vector2(hud._pad_l + (hud._w - hud._pad_l) * 0.5, hud._pad_t + 60.0))
	await get_tree().create_timer(0.2, true, false, true).timeout
	var p_resume: bool = not get_tree().paused and not hud._paused_ui and not hud._codex_open
	var pause_row: bool = p_open and p_still and p_resume
	if not pause_row:
		ok = false
	print("[HEROPROBE] 暂停内图鉴 开=", p_open, " 关后仍暂停=", p_still, " 点别处恢复=", p_resume,
		" -> ", "PASS" if pause_row else "FAIL")

	# 选人界面切到 caramel 后结束后：图鉴/选人再布局恢复正常
	hud._layout_size(Vector2(w0, h0))
	print("[HEROPROBE] 全部 -> ", "PASS" if ok else "FAIL")
	get_tree().quit()


func _finish(win: bool) -> void:
	if _result != 0:
		return
	_result = 1 if win else 2
	# 终局这一下还在慢动作里停 1.6s：手指可能正推着摇杆/按着技能，
	# 不收掉的话收尾画面会留着一个"卡住的摇杆头"，读起来像输入失灵。
	if hud != null:
		hud.release_all_touches()
	var stats := result_stats()
	# 机器人跑平衡测试时默认不写存档，否则几百局会把玩家的真实战绩冲掉。
	# 要验证留存本身时加 --record，让机器人局也落盘。
	# 验收用的演示局（--win/--lose/--vat 等）本来就是伪造的胜负，
	# 写进存档会把"最快通关"刷成 2 秒，真实记录从此没有意义。
	if not _demo_run and (_record or not _bot):
		stats.merge(Records.submit(win, stats), true)
	print("[RESULT] win=", win, " ", JSON.stringify(result_stats()), " buys=", _bot_buys)
	Sfx.stop_bgm(1.2)
	Sfx.play("win" if win else "lose", -3.0)
	# 慢动作收尾：胜负那一下必须"停住"，否则旗子刚立起来小兵就糊脸上了。
	# create_timer 这里必须 ignore_time_scale，不然放慢之后计时器自己也被拖慢，
	# 0.35 倍速下 1.6 秒会变成 4.5 秒。
	Engine.time_scale = 0.35
	var t := get_tree().create_timer(1.6, true, false, true)
	t.timeout.connect(func() -> void:
		Engine.time_scale = 1.0
		if hud != null:
			hud.show_result(win, stats)
	)


func result_stats() -> Dictionary:
	var mm := int(_elapsed) / 60
	var ss := int(_elapsed) % 60
	return {
		"time": "%d:%02d" % [mm, ss],
		"secs": int(_elapsed),
		"kills": _kills,
		"candy": int(round(_vat_fill * float(Balance.VAT_CAP))),
		"gear": _owned.size(),
		"tier": _tier,
		"revives": _revives,
	}


func _sync_hud() -> void:
	if hud == null:
		return
	hud.set_hp(hero.hp, hero.max_hp)
	if boss != null and is_instance_valid(boss):
		hud.set_boss_hp(boss.hp, boss.max_hp)
	hud.set_cooldown(1, float(_cd["nova"]) / float(Balance.SKILLS["nova"]["cd"]))
	hud.set_cooldown(2, float(_cd["shield"]) / float(Balance.SKILLS["shield"]["cd"]))
	hud.set_cooldown(3, float(_cd["stone"]) / float(Balance.SKILLS["stone"]["cd"]))
	hud.set_cooldown(0, _atk_cd / maxf(atk_cd(), 0.01))
	hud.set_candy(_candy, _vat_fill)
	hud.set_progress(_tier, _revives, _elapsed)


# ---------------------------------------------------------------- 攻击
func _nearest_enemy(from: Vector2, max_d: float) -> Unit:
	var best: Unit = null
	var bd := max_d
	for c in creeps:
		if c.dead or not is_instance_valid(c):
			continue
		var d := from.distance_to(c.position)
		if d < bd:
			bd = d
			best = c
	if best == null and boss != null and is_instance_valid(boss) and not boss.dead:
		var db := from.distance_to(boss.position)
		if db < bd:
			best = boss
	return best


func _fire(src: Unit, tgt: Unit) -> void:
	if tgt == null or not is_instance_valid(tgt):
		return
	var hd: Dictionary = Balance.HEROES.get(hero_id, {})
	var dir := Vector2(src.facing, 0.0)
	if dir.length() < 0.01:
		dir = Vector2.RIGHT
	var h := def_height(src)
	# 出手点从"身前的手/武器尖"出发，而不是脚底中心：弹道一出来就在人前面
	var from := src.position + Vector2(src.facing * 24.0, -h * 0.56)
	var to := tgt.position + Vector2(0, -def_height(tgt) * 0.5)
	# 三英雄三套弹道（数值来自 Balance.HEROES，装备再叠可见变化）：
	#   star    星屑（芙蕾）  —— 粉白四芒星，轻微追踪
	#   cleaver 重刃（布蕾）  —— 琥珀旋转月牙，慢而厚
	#   dart    糖针（慕斯）  —— 青色细针，快而长尾
	var kind: String = String(hd.get("proj_kind", "star"))
	var col: Color = hd.get("proj_color", Color(1.0, 0.78, 0.36))
	var glow: Color = hd.get("proj_glow", col.lightened(0.32))
	var rad: float = float(hd.get("proj_radius", 6.4))
	var trail: float = float(hd.get("proj_trail", 34.0))
	var speed: float = float(hd.get("proj_speed", 1040.0))
	var homing: float = float(hd.get("proj_homing", 2.0))
	if _owned.has("blade"):
		# 焦糖重刃：更粗、更沉、往金色偏
		rad += 2.2
		trail += 10.0
		speed = maxf(speed - 120.0, 720.0)
		col = col.lerp(Color(1.0, 0.60, 0.20), 0.55)
		glow = glow.lerp(Color(1.0, 0.82, 0.42), 0.5)
	if _owned.has("pop"):
		# 跳跳糖：更细更急
		rad = maxf(rad - 1.2, 3.8)
		trail += 8.0
		speed += 80.0
	var fx_info := {"kind": kind, "color": col, "glow": glow}
	AttackFx.shot(self, from, dir, hero_id, fx_info)
	Sfx.play_var("fire", -17.0, 0.07)
	if _proj != null:
		var p = _proj.spawn(self, {
			"from": from,
			"to": to,
			"target": tgt,
			"speed": speed,
			"homing": homing,
			"color": col,
			"glow": glow,
			"radius": rad,
			"trail": trail,
			"kind": kind,
			"life": 2.5,
		})
		if p != null and p.has_signal("impacted"):
			_shots += 1
			_last_shot_kind = kind
			p.impacted.connect(func(pos, t): _on_hit(pos, t, src))
		return
	# 弹道模块没就绪时的退化表现，保证画面不断
	AttackFx.impact(self, to, dir, fx_info)
	_on_hit(to, tgt, src)


func _on_hit(pos: Vector2, target, src: Unit) -> void:
	_hits += 1
	if target == null or not is_instance_valid(target) or not (target is Unit):
		return
	var u := target as Unit
	if u.dead:
		return
	# 命中反馈链：闪白（take_hit 内部）→ 击退 → 飘字 → 命中回响 → 溅射
	var dmg := atk_dmg()
	var killed := u.take_hit(dmg)
	u.knock(u.position - src.position, 8.0)
	DmgText.pop(self, pos + Vector2(0, -12), int(dmg), false)
	Sfx.play_var("hit", -9.0, 0.08)
	# 三位英雄各自的命中回响（星芒 / 重环 / 细环），装备再叠一层
	var hd: Dictionary = Balance.HEROES.get(hero_id, {})
	var fcol: Color = hd.get("proj_color", Color(1.0, 0.78, 0.36))
	if _owned.has("blade"):
		fcol = fcol.lerp(Color(1.0, 0.60, 0.20), 0.55)
	var fdir := Vector2.RIGHT
	if src != null and is_instance_valid(src):
		var dv := pos - src.position
		if dv.length() > 0.5:
			fdir = dv.normalized()
	AttackFx.impact(self, pos, fdir,
		{"kind": String(hd.get("proj_kind", "star")), "color": fcol})
	if _owned.has("blade"):
		# 重刃：命中炸得更狠，多一圈冲击环
		Fx.burst(self, pos, Color(1.0, 0.58, 0.20), 18, 285.0)
		Fx.ring(self, pos, Color(1.0, 0.72, 0.32), 36.0, 0.22)
	if _owned.has("pop"):
		# 跳跳糖：主目标身上炸出一簇糖屑，附近敌人吃 35% 溅射。
		# 这一段让"买了跳跳糖"在清小兵时能被明显感觉到，而不只是攻速快一点。
		Fx.burst(self, pos + Vector2(randf_range(-8.0, 8.0), randf_range(-12.0, -2.0)),
			Color(1.0, 0.56, 0.74), 10, 210.0)
		for c in creeps.duplicate():
			if c == u or c.dead or not is_instance_valid(c):
				continue
			if c.position.distance_to(pos) <= 78.0:
				if c.take_hit(dmg * 0.35):
					_on_kill(c)
	if killed:
		_on_kill(u)


func _separate() -> void:
	var all: Array[Unit] = []
	if not hero.dead:
		all.append(hero)
	for c in creeps:
		if not c.dead and is_instance_valid(c):
			all.append(c)
	# Boss 也进推挤表：它 push_r=84，英雄会自然被顶到身前，不会"站进肚子里"
	if boss != null and is_instance_valid(boss) and not boss.dead:
		all.append(boss)
	for i in all.size():
		for j in range(i + 1, all.size()):
			var a := all[i]
			var b := all[j]
			if not is_instance_valid(a) or not is_instance_valid(b):
				continue
			var d := a.position.distance_to(b.position)
			var min_d: float = float(a.def["push_r"]) + float(b.def["push_r"])
			if d < min_d and d > 0.001:
				var push := (b.position - a.position) / d * (min_d - d) * 0.5
				# Boss 是"不可推动的墙"：它一被推就会无视剧情脚本站到奇怪的位置，
				# 而它一旦压住主角，主角整张图就消失了（体型差两倍多）。
				# 所以和 Boss 的碰撞把位移**全给另一方**，Boss 自己不动。
				if b == boss:
					a.position -= push * 2.0
				elif a == boss:
					b.position += push * 2.0
				else:
					a.position -= push
					b.position += push


func def_height(u: Unit) -> float:
	return float(u.def["height"])


# ---------------------------------------------------------------- 验收接口
## 子节点类型直方图：用来判断"节点数一直在涨"到底是特效没回收还是真在跑。
func _child_hist() -> Dictionary:
	var h := {}
	for ch in get_children():
		var k: String = ch.get_class()
		h[k] = int(h.get(k, 0)) + 1
	return h


func debug_state() -> Dictionary:
	var units: Array = []
	for c in creeps:
		if is_instance_valid(c):
			units.append(c.state())
	return {
		"fps": Engine.get_frames_per_second(),
		"ts": snappedf(Engine.time_scale, 0.001),
		"hs_n": _hitstops,
		"proc_ms": snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, 0.01),
		"phys_ms": snappedf(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, 0.01),
		"draw": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		"fx_nodes": get_child_count(),
		"fx_types": _child_hist(),
		"fx_budget": Fx.stats(),
		"dmgtext": DmgText.stats(),
		"hero": hero.state(),
		"boss": boss.state() if is_instance_valid(boss) else null,
		"boss_ai": boss_ai.state_name() if boss_ai != null else "",
		"bossfx": _bossfx_n.duplicate(),
		"boss_aura": _boss_aura.state() if _boss_aura != null and is_instance_valid(_boss_aura) else {},
		"creeps_alive": creeps.filter(func(c): return is_instance_valid(c) and not c.dead).size(),
		"brutes_alive": creeps.filter(func(c): return is_instance_valid(c) and not c.dead and c.kind == "brute").size(),
		"units": units.slice(0, 3),
		"hits": _hits,
		"shots": _shots,
		"last_shot_kind": _last_shot_kind,
		"lunge": snappedf(hero._lunge_px, 0.01),
		"swing": snappedf(hero._swing, 0.001),
		"proj_ready": _proj != null,
		"hud": hud != null,
		"joy": [snappedf(_joy.x, 0.01), snappedf(_joy.y, 0.01)],
		"cd": [snappedf(float(_cd["nova"]), 0.01), snappedf(float(_cd["shield"]), 0.01),
			snappedf(float(_cd["stone"]), 0.01)],
		"shield": snappedf(_shield_t, 0.01),
		"candy": _candy,
		"vat": snappedf(_vat_fill, 0.01),
		"won": _won,
		"result": _result,
		"tier": _tier,
		"revives": _revives,
		"elapsed": snappedf(_elapsed, 0.1),
		"kills": _kills,
		"gear": _owned,
		"stats": _stats,
		"hero_id": hero_id,
		"menu": _in_menu,
		"codex": hud._codex_open if hud != null else false,
		"menu_sel": hud._menu_sel if hud != null else "",
		"spd": snappedf(hero_speed(), 0.1),
		"atk_cd": snappedf(atk_cd(), 0.001),
		"atk_dmg": snappedf(atk_dmg(), 0.1),
		"range": snappedf(atk_range(), 0.1),
		"gear_trail": (_gear_fx._trail.size() if _gear_fx != null else -1),
		"camera": [camera.position.x, camera.position.y],
	}
