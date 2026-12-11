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
	"boss": 4200.0,
}

# ---------------------------------------------------------------- 移动
const SPEED := {
	"hero": 210.0,
	"creep": 96.0,
	"boss": 74.0,
}

# ---------------------------------------------------------------- 战斗
const HERO_ATK_RANGE := 260.0
const HERO_ATK_CD := 0.42
const HERO_ATK_DMG := 26.0
const HERO_REGEN := 10.0
const CREEP_ATK_RANGE := 64.0
const CREEP_ATK_CD := 1.15
const CREEP_ATK_DMG := 8.0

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
const VAT_CAP := 18
const CANDY_CREEP := 1
const CANDY_BOSS := 8
# 击杀后糖在地上停留多久再被"自动捡起"（0 = 立刻到手，不做掉落物）
const CANDY_DROP := 0.0
