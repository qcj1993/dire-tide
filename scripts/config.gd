class_name Balance
extends RefCounted
## 数值总表。所有可调参数集中在这里，逻辑代码不写魔法数字。
## 改平衡只动这个文件。

# ---------------------------------------------------------------- 单位外观
# height : 贴图在世界里的高度（像素）
# hurt_r : 受击半径 —— 与贴图可见轮廓的"躯干"对齐
# push_r : 推挤半径 —— 单位互相分离用，略大于受击半径
const UNITS := {
	"hero": {
		"tex": "res://assets/units/hero.png",
		"height": 118.0,
		"hurt_r": 20.0,
		"push_r": 34.0,
		"shadow": 1.25,
		"ring": true,
		"bar": 1.0,
		"bob": 1.5,
	},
	"creep": {
		"tex": "res://assets/units/creep_melee.png",
		"height": 62.0,
		"hurt_r": 15.0,
		"push_r": 26.0,
		"shadow": 1.35,
		"ring": false,
		"bar": 0.55,
		"bob": 1.0,
	},
	# 精英兵：以前沿用 creep_melee 贴图、整体推成紫调。现在有专属原画：
	# 重甲石像鬼 + 紫色甲壳 + 琥珀尖刺，剪影一眼就和圆头南瓜兵分开。
	"brute": {
		"tex": "res://assets/units/creep_brute.png",
		"height": 86.0,
		"hurt_r": 19.0,
		"push_r": 32.0,
		"shadow": 1.45,
		"ring": false,
		"bar": 0.72,
		"bob": 1.2,
	},
	# 远程兵：专属原画——青色兜帽哥布林 + 糖浆球法杖 + 背后小锅。
	# 加它的理由不是"多一种怪"，是**走位**：只有近战的时候，玩家站在原地
	# 把刀砍出去就够了，移动键只剩"追杀"一个用途；
	# 有了能隔着 200px 扔东西的兵，站着不动就一定会掉血，走位才有价值。
	"spitter": {
		"tex": "res://assets/units/creep_spitter.png",
		"height": 58.0,
		"hurt_r": 14.0,
		"push_r": 23.0,
		"shadow": 1.30,
		"ring": false,
		"bar": 0.48,
		"bob": 1.35,
	},
	"boss": {
		"tex": "res://assets/units/boss.png",
		"height": 250.0,
		"hurt_r": 72.0,
		"push_r": 84.0,
		"shadow": 0.85,
		"ring": false,
		"bar": 2.0,
		"bob": 2.2,
	},
}

# ---------------------------------------------------------------- 血量
const HP := {
	"hero": 620.0,
	"creep": 90.0,
	"spitter": 62.0,
	"brute": 240.0,
	"boss": 4200.0,
}

# ---------------------------------------------------------------- 移动
const SPEED := {
	"hero": 210.0,
	"creep": 96.0,
	"spitter": 84.0,
	"brute": 79.0,
	"boss": 74.0,
}

# ---------------------------------------------------------------- 战斗
const HERO_ATK_RANGE := 260.0
const HERO_ATK_CD := 0.42
const HERO_ATK_DMG := 26.0
const HERO_REGEN := 8.0
const CREEP_ATK_RANGE := 64.0
const CREEP_ATK_CD := 1.15
const CREEP_ATK_DMG := 11.0

# 敌人攻击参数按兵种分开。精英兵慢、够不到这么远没意义，所以射程给大一点，
# 但出手更慢——玩家有 1.45 秒可以撤，而不是被连续贴脸按死。
const ENEMY_ATK := {
	"creep": {"range": 64.0, "cd": 1.15, "dmg": 11.0},
	# 投手：射程 210、出手慢、单发不疼，但"站着不动就会一直挨打"
	"spitter": {"range": 210.0, "cd": 2.35, "dmg": 9.0},
	"brute": {"range": 74.0, "cd": 1.45, "dmg": 22.0},
}

# ---------------------------------------------------------------- 技能
# cd    : 冷却（秒）
# pre   : 前摇（秒）—— 表现层延迟爆发，判定也延后到这里，音画同步靠它
# dmg   : 伤害
# radius: 作用半径
const SKILLS := {
	# 三招的配色按"糖果"取，且刻意避开场上已有的身份色：
	# 主角绿 / 精英紫 / 投手青 / Boss 橙棕。
	# nova=糖霜粉白（暖粉，和冷紫拉开） / shield=糖玻璃青（薄荷） / stone=焦糖金棕。
	"nova": {
		"cd": 6.0, "pre": 0.20, "dmg": 58.0, "radius": 168.0,
		"color": Color(1.00, 0.62, 0.78),
	},
	"shield": {
		"cd": 10.0, "pre": 0.18, "dur": 4.0,
		"color": Color(0.58, 0.94, 0.84),
	},
	"stone": {
		"cd": 8.0, "pre": 0.20, "dmg": 96.0, "radius": 132.0,
		"color": Color(0.98, 0.68, 0.30),
	},
}

# ---------------------------------------------------------------- 技能连携
# 三招不再是各放各的：nova 给敌人裹糖霜，后续技能吃到标记有额外收益。
# 设计约束：连携是"奖励打对顺序"，不是"必须按序列才能玩"——
# 单招仍然完整可用，连携只是把收益抬高，避免新手因为不会连招而卡关。
const COMBO := {
	"sugar_dur": 5.0,        # nova 挂上的糖霜持续多久：够玩家看清→决定接什么，但不至于跨整个波次
	"shatter_mul": 1.75,    # stone 命中糖霜目标的伤害倍率（焦糖脆裂）
	"shatter_radius": 62.0, # 脆裂的溅射范围：被砸碎的糖壳崩到周围一圈
	"guard_radius_mul": 1.28,  # 护盾期间放 nova：范围放大（糖霜护佑）
	"guard_shield_add": 1.2,   # 护盾期间放 nova：护盾延长秒数
}

# ---------------------------------------------------------------- 英雄
# 开局可选的守夜人。不是换皮：每个英雄真的改数值/技能参数，但都保证能通关。
# 基准英雄 "sugar" 是全 1.0 的中性值（只多给糖霜持续），机器人/验收默认用它，
# 所以加英雄不会改动既有平衡测试的结果；另两位走"重装换血"和"敏捷风筝"。
const HERO_ORDER := ["sugar", "caramel", "toffee"]
const HEROES := {
	"sugar": {
		"name": "芙蕾",
		"title": "糖霜女巫",
		"role": "均衡 · 中距控场",
		"tagline": "数值最稳的新手之选；糖霜挂得更久，连招窗口更宽。",
		"color": Color(1.00, 0.62, 0.78),
		# 普攻弹道：星屑（粉白四芒星，边飞边转，带轻微追踪）
		"proj_kind": "star",
		"proj_color": Color(1.00, 0.62, 0.82),
		"proj_glow": Color(1.00, 0.88, 0.94),
		"proj_radius": 6.4, "proj_speed": 1040.0, "proj_trail": 34.0, "proj_homing": 2.4,
		"portrait": "res://assets/units/hero_sugar.png",
		"bars": [3.0, 3.0, 3.0],
		"hp_mul": 1.0, "speed_mul": 1.0, "atk_mul": 1.0, "atk_cd_mul": 1.0, "range_mul": 1.0,
		"stone_cd_mul": 1.0, "shield_dur_mul": 1.0, "shield_cut": 0.45,
		"sugar_dur_mul": 1.30,
		"passive": "糖霜亲和：新星挂上的糖霜多留 1.5 秒（5s → 6.5s）",
	},
	"caramel": {
		"name": "布蕾",
		"title": "焦糖骑士",
		"role": "重装 · 贴脸爆发",
		"tagline": "血厚、普攻重，但腿短手短；护盾更硬更久，适合顶在怪堆里换血。",
		"color": Color(1.00, 0.74, 0.34),
		# 普攻弹道：焦糖重刃（琥珀色旋转月牙，慢而厚，命中环更重）
		"proj_kind": "cleaver",
		"proj_color": Color(1.00, 0.68, 0.26),
		"proj_glow": Color(1.00, 0.83, 0.46),
		"proj_radius": 8.8, "proj_speed": 820.0, "proj_trail": 48.0, "proj_homing": 1.3,
		"portrait": "res://assets/units/hero_caramel.png",
		"bars": [4.5, 4.0, 2.0],
		"hp_mul": 1.25, "speed_mul": 0.94, "atk_mul": 1.20, "atk_cd_mul": 1.08, "range_mul": 0.86,
		"stone_cd_mul": 1.0, "shield_dur_mul": 1.25, "shield_cut": 0.52,
		"sugar_dur_mul": 1.0,
		"passive": "焦糖厚壳：护盾时长 +25%，减伤 45% → 52%",
	},
	"toffee": {
		"name": "慕斯",
		"title": "太妃游侠",
		"role": "敏捷 · 拉扯消耗",
		"tagline": "跑得快、出手快、手更长，但身板最脆；靠风筝和陨石磨。",
		"color": Color(0.52, 0.90, 1.00),
		# 普攻弹道：太妃糖针（细而快的青色飞针，长尾双线）
		"proj_kind": "dart",
		"proj_color": Color(0.48, 0.94, 1.00),
		"proj_glow": Color(0.74, 0.99, 1.00),
		"proj_radius": 4.8, "proj_speed": 1400.0, "proj_trail": 46.0, "proj_homing": 2.2,
		"portrait": "res://assets/units/hero_toffee.png",
		"bars": [2.0, 3.5, 4.5],
		"hp_mul": 0.88, "speed_mul": 1.12, "atk_mul": 0.92, "atk_cd_mul": 0.82, "range_mul": 1.12,
		"stone_cd_mul": 0.85, "shield_dur_mul": 1.0, "shield_cut": 0.45,
		"sugar_dur_mul": 1.0,
		"passive": "太妃脚步：移速 +12%，陨石冷却 -15%",
	},
}

# 护盾减伤比例（基准；实际取值看当前英雄的 shield_cut）
const SHIELD_CUT := 0.45
# 英雄重生时间
const RESPAWN := 3.0

# ---------------------------------------------------------------- 夜宴经济
# 糖果同时是"胜利进度"和"装备货币"，这个二选一就是全场的核心张力：
#   存进罐子 = 离胜利更近，但身上什么都没有；
#   买装备   = 打得更快、杀得更多，但罐子涨得慢。
# 所以罐子不能设得太小，否则买装备等于自杀；也不能太大，否则一局拖太久。
#
# 实测两轮才定下来的 55：
#   18 颗 → 40 秒通关，"先买装还是先存糖"完全没有讨论空间；
#   30 颗 → 机器人 63 秒通关、一件装备没买。因为糖到手就能立刻存，
#            买装备等于把 3~5 颗糖从胜利条上拿走，却是纯粹的负收益。
# 只有当"通关本身要花掉一两分钟"时，装备带来的清怪速度才折得回来，
# 二选一才真的成立。造价仍保持 3~5：第一件三颗糖就能买，开局不能等。
const VAT_CAP := 55
const CANDY_CREEP := 1
const CANDY_BRUTE := 2
const CANDY_BOSS := 12
# 击杀后糖在地上停留多久再被"自动捡起"（0 = 立刻到手，不做掉落物）
const CANDY_DROP := 0.0


# ---------------------------------------------------------------- 难度曲线
# 不设曲线的话，"罐子还差 10 颗"和"罐子还差 2 颗"打起来一模一样，
# 后半局就变成了无风险重复劳动。这里用纯时间驱动（不看玩家表现），
# 因为时间压力才是"要不要先买装备"这个决策的真正代价。
# 难度曲线必须在"一局之内"走完，否则后几档白写。
# 28 秒 → 1:40 只到第 4 档；20 秒 → 连携后 1:12 通关只到第 4 档；
# 14 秒 → 最快 70 秒能摸到第 6 档，慢速局在末段维持满档压力。
const TIER_EVERY := 14.0        # 每隔多少秒涨一档
const TIER_MAX := 6
const TIER_HP_STEP := 0.20      # 每档小兵血量 +20%
const TIER_CAP_STEP := 2        # 每档同屏上限 +2
# 投手的出现概率：约每 4 只小兵里有 1 只。再高的话近战压力会被远程完全盖住，
# 玩家只需要一直跑，反而没有"贴脸换血"的紧张感。
const SPITTER_CHANCE := 0.26
const ALIVE_CAP_BASE := 8
const ALIVE_CAP_MAX := 14
const ELITE_FROM_TIER := 2      # 第二档开始出精英兵
const ELITE_CHANCE := 0.18
const ELITE_CHANCE_STEP := 0.10
const ELITE_CHANCE_MAX := 0.55

# 复活次数：给 3 次。无限复活等于没有失败条件，
# 玩家就敢拿脸去顶石像的咆哮，那所有走位设计都白做了。
const REVIVES := 3
