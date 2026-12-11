import io

p = 'scripts/unit.gd'
s = io.open(p, encoding='utf-8').read()

# 1) 受击横向甩动状态
s = s.replace('''var _sq_impulse := 0.0           # 受击/落地的瞬时压缩''',
'''var _sq_impulse := 0.0           # 受击/落地的瞬时压缩
var _bend_hit := 0.0             # 受击时整条身子被推开的横向弯曲（px），指数回落
var _arm := 0.0                  # 上身的额外甩动（挥砍时手臂/武器那一下）''')

# 2) 驱动改用 bend / knee / arm
old = '''	_mat.set_shader_parameter("lean", (_lean + _swing) * facing)
	_mat.set_shader_parameter("stride", sin(_phase) * 0.14 * gait * facing)
	_mat.set_shader_parameter("squash", _sq)'''
new = '''	_mat.set_shader_parameter("lean", (_lean + _swing) * facing)
	_mat.set_shader_parameter("squash", _sq)

	# 腿部摆动：脚往一边、髋往另一边，肩再回一点 —— 这一根正弦就是"迈步"的本体。
	# 幅度按体型给（大块头腿短、摆得少），不然小兵会像在跳踢踏舞。
	var h: float = float(def["height"])
	var amp: float = h * 0.055 * gait
	_mat.set_shader_parameter("bend", sin(_phase) * amp + _bend_hit * facing)
	# 小腿甩动：二倍频，跟脚的方向差半拍，看起来才有"甩"而不只是"摆"
	_mat.set_shader_parameter("knee", sin(_phase * 2.0 + 1.1) * amp * 0.42)
	# 上身反向跟随 + 挥砍那一下的手臂甩动
	_mat.set_shader_parameter("arm", -sin(_phase) * amp * 0.55 * facing + _arm * facing)
	_mat.set_shader_parameter("hip", 0.70)'''
assert old in s
s = s.replace(old, new)

# 3) 衰减
s = s.replace('''	_sq_impulse = maxf(0.0, _sq_impulse - delta * 1.15)''',
'''	_sq_impulse = maxf(0.0, _sq_impulse - delta * 1.15)
	_bend_hit = lerpf(_bend_hit, 0.0, clampf(delta * 6.5, 0.0, 1.0))
	_arm = lerpf(_arm, 0.0, clampf(delta * 7.5, 0.0, 1.0))''')
io.open(p, 'w', encoding='utf-8').write(s)
print('[OK] unit bend driven')

# 4) swing()：给手臂一个真实甩动
s = io.open(p, encoding='utf-8').read()
old2 = '''	var t := create_tween()
	t.tween_property(self, "_swing", -0.26 * power, 0.07)
	t.tween_property(self, "_swing", 0.52 * power, 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(self, "_swing", 0.0, 0.17).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)'''
new2 = '''	var t := create_tween()
	t.set_parallel(true)
	t.tween_property(self, "_swing", -0.26 * power, 0.07)
	# 手臂比身子早半个身位动、也早收：拉弓时往回抽，甩出去时冲在前面
	t.tween_property(self, "_arm", -float(def["height"]) * 0.06 * power, 0.06)
	t.chain().tween_property(self, "_swing", 0.52 * power, 0.09)\\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(self, "_arm", float(def["height"]) * 0.16 * power, 0.09)\\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.chain().tween_property(self, "_swing", 0.0, 0.17).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(self, "_arm", 0.0, 0.17).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)'''
assert old2 in s, 'swing not found'
s = s.replace(old2, new2)
io.open(p, 'w', encoding='utf-8').write(s)
print('[OK] swing arm')
