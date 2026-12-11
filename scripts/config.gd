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
	# 精英兵：同一个贴图放大 1.35 倍 + 推成紫调。
	# 不新画一张图是有意为之——剪影一致才让人一眼认出"这是小兵里的头目"，
	# 换造型反而要多花一次认知成本。
	"brute": {
		"tex": "res://assets/units/creep_melee.png",
		"height": 84.0,
		"hurt_r": 19.0,
		"push_r": 32.0,
		"shadow": 1.45,
		"ring": false,
		"bar": 0.72,
		"bob": 1.2,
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
	"brute": 240.0,
	"boss": 4200.0,
}

# ---------------------------------------------------------------- 移动
const SPEED := {
	"hero": 210.0,
	"creep": 96.0,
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
	"brute": {"range": 74.0, "cd": 1.45, "dmg": 22.0},
}

# ---------------------------------------------------------------- 技能
# cd    : 冷却（秒）
# pre   : 前摇（秒）—— 表现层延迟爆发，判定也延后到这里，音画同步靠它
# dmg   : 伤害
# radius: 作用半径
const SKILLS := {
	"nova": {
		"cd": 6.0, "pre": 0.20, "dmg": 58.0, "radius": 168.0,
		"color": Color(0.48, 0.78, 1.00),
	},
	"shield": {
		"cd": 10.0, "pre": 0.18, "dur": 4.0,
		"color": Color(0.42, 0.82, 1.00),
	},
	"stone": {
		"cd": 8.0, "pre": 0.20, "dmg": 96.0, "radius": 132.0,
		"color": Color(0.78, 0.64, 0.40),
	},
}

# 护盾减伤比例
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
const TIER_EVERY := 28.0        # 每隔多少秒涨一档
const TIER_MAX := 6
const TIER_HP_STEP := 0.20      # 每档小兵血量 +20%
const TIER_CAP_STEP := 2        # 每档同屏上限 +2
const ALIVE_CAP_BASE := 8
const ALIVE_CAP_MAX := 14
const ELITE_FROM_TIER := 2      # 第二档开始出精英兵
const ELITE_CHANCE := 0.18
const ELITE_CHANCE_STEP := 0.10
const ELITE_CHANCE_MAX := 0.55

# 复活次数：给 3 次。无限复活等于没有失败条件，
# 玩家就敢拿脸去顶石像的咆哮，那所有走位设计都白做了。
const REVIVES := 3
