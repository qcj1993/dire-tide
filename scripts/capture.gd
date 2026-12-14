extends Node
## 截图/状态验收器（autoload）
## 只在带命令行参数时工作，正常游玩完全无副作用。
##
##   godot --path . -- --cap=0.5,3,12 --out=res://shots --tag=battle
##
## 每到一个时间点：等这一帧真正画完 → 存 PNG → 打印当前场景的 debug_state() JSON。
## 最后一个时间点之后退出。这样我（或 CI）能拿到"画面 + 数据"两份证据。

var _times: Array[float] = []
var _idx := 0
var _acc := 0.0
var _out_dir := "res://shots"
var _tag := "f"
var _active := false


func _ready() -> void:
	var cap := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--cap="):
			cap = a.substr(6)
		elif a.begins_with("--out="):
			_out_dir = a.substr(6)
		elif a.begins_with("--tag="):
			_tag = a.substr(6)
	if cap.is_empty():
		return
	for s in cap.split(","):
		var v := float(s.strip_edges())
		if v >= 0.0:
			_times.append(v)
	_times.sort()
	_active = true
	# 验收器必须不受暂停影响：--pause 这类开关就是要"暂停着截图"，
	# 如果它自己也跟着冻住，就永远拍不到暂停遮罩。
	process_mode = Node.PROCESS_MODE_ALWAYS
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out_dir))
	print("[CAP] armed ", _times, " -> ", _out_dir)


func _process(delta: float) -> void:
	if not _active:
		return
	_acc += delta
	if _idx >= _times.size():
		return
	if _acc >= _times[_idx]:
		var t := _times[_idx]
		_idx += 1
		_grab(t)
		if _idx >= _times.size():
			await get_tree().create_timer(0.15).timeout
			get_tree().quit()


func _grab(t: float) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := "%s/%s_t%04.1f.png" % [_out_dir, _tag, t]
	var err := img.save_png(path)
	print("[SHOT] ", path, "  err=", err)

	var scene := get_tree().current_scene
	if scene != null and scene.has_method("debug_state"):
		var st = scene.debug_state()
		print("[STATE %04.1f] " % t, JSON.stringify(st))
