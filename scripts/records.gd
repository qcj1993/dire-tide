extends Node
## 战绩留存（autoload "Records"）
##
## 为什么必须做：之前一局打完什么都不留，"再来一局"没有参照物——
## 玩家不知道自己有没有进步，击杀 60 和 20 是同一句话。结算卡上多一行
## "最快通关 / 战绩"，就把每一局从孤立事件变成了可比较的记录。
##
## 走 user:// 而不是 res://：iOS 上 res:// 在只读包里，写进去会静默失败。
## 用 ConfigFile 而不是 JSON：Godot 原生处理 Array[Dictionary] 的类型，
## 自己拼 JSON 在版本升级时很容易把存档写坏。

const PATH := "user://records.cfg"
const SECTION := "story"
const RECENT_MAX := 6

var data := {}


func _ready() -> void:
	load_all()


func _defaults() -> Dictionary:
	return {
		"games": 0,       # 总局数
		"wins": 0,        # 胜场
		"best_secs": 0,   # 最快通关秒数；0 = 还没赢过
		"best_kills": 0,  # 单局最高击杀（不论胜负）
		"streak": 0,      # 当前连胜
		"best_streak": 0, # 最长连胜
		"recent": [],     # 最近 RECENT_MAX 局：[{w, sec, kills}]
		"hero": "sugar",  # 上次选的英雄（开局选人界面高亮）
	}


func load_all() -> void:
	data = _defaults()
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	# 逐字段读而不是整块替换：旧版本存档缺字段时不会得到 null
	for k in data.keys():
		if cfg.has_section_key(SECTION, k):
			data[k] = cfg.get_value(SECTION, k, data[k])
	# 类型兜底：手改坏 / 老版本格式不该让结算卡崩掉
	data["games"] = maxi(int(data.get("games", 0)), 0)
	data["wins"] = maxi(int(data.get("wins", 0)), 0)
	data["best_secs"] = maxi(int(data.get("best_secs", 0)), 0)
	data["best_kills"] = maxi(int(data.get("best_kills", 0)), 0)
	data["streak"] = maxi(int(data.get("streak", 0)), 0)
	data["best_streak"] = maxi(int(data.get("best_streak", 0)), 0)
	if not data["recent"] is Array:
		data["recent"] = []
	if not Balance.HEROES.has(String(data.get("hero", "sugar"))):
		data["hero"] = "sugar"


func save_all() -> void:
	var cfg := ConfigFile.new()
	for k in data.keys():
		cfg.set_value(SECTION, k, data[k])
	var err := cfg.save(PATH)
	if err != OK:
		push_warning("[Records] 存档写入失败 err=%d" % err)


## 一局结束调用。返回本次是否破纪录，供结算卡高亮。
func submit(win: bool, stats: Dictionary) -> Dictionary:
	var sec := maxi(int(stats.get("secs", 0)), 0)
	var kills := maxi(int(stats.get("kills", 0)), 0)
	var old_best: int = int(data["best_secs"])

	data["games"] = int(data["games"]) + 1
	var new_best_time := false
	var new_best_kills := false

	if kills > int(data["best_kills"]):
		data["best_kills"] = kills
		new_best_kills = true

	if win:
		data["wins"] = int(data["wins"]) + 1
		# 只在胜利时记最快通关：失败局没有"通关时间"可言
		if old_best <= 0 or sec < old_best:
			data["best_secs"] = sec
			new_best_time = true
		data["streak"] = int(data["streak"]) + 1
		if int(data["streak"]) > int(data["best_streak"]):
			data["best_streak"] = int(data["streak"])
	else:
		data["streak"] = 0

	var recent: Array = data["recent"]
	recent.push_front({"w": 1 if win else 0, "sec": sec, "kills": kills})
	while recent.size() > RECENT_MAX:
		recent.pop_back()
	data["recent"] = recent

	save_all()
	return {
		"new_best_time": new_best_time,
		"new_best_kills": new_best_kills,
		"best_secs": int(data["best_secs"]),
		"wins": int(data["wins"]),
		"games": int(data["games"]),
		"streak": int(data["streak"]),
	}


func hero_pref() -> String:
	var h := String(data.get("hero", "sugar"))
	return h if Balance.HEROES.has(h) else "sugar"


func set_hero(id: String) -> void:
	if not Balance.HEROES.has(id):
		return
	if String(data.get("hero", "sugar")) == id:
		return
	data["hero"] = id
	save_all()


func fmt_time(sec: int) -> String:
	if sec <= 0:
		return "--:--"
	return "%d:%02d" % [sec / 60, sec % 60]


## 最近若干局的胜负序列，例如 "胜负胜胜负"；结算卡上比数字更直观
func recent_marks() -> String:
	var s := ""
	for r in data["recent"]:
		s += "胜" if int(r.get("w", 0)) == 1 else "负"
	return s
