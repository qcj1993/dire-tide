import io

# ---- 1) 倾角放大到肉眼可读 ----
p = "scripts/unit.gd"
s = io.open(p, encoding="utf-8").read()
a = '\tvar want: float = clampf(_vel.x / 430.0, -1.0, 1.0) * 0.20'
b = ('\t# 分母取 300 而不是 430：角色跑起来大约 230，除 430 只剩 6 度，看不太出来。\n'
     '\t# 现在满速大约 10~12 度，是"明显在跑"又不至于歪倒的量。\n'
     '\tvar want: float = clampf(_vel.x / 300.0, -1.0, 1.0) * 0.24')
assert a in s
s = s.replace(a, b)
io.open(p, "w", encoding="utf-8").write(s)
print("lean scaled")

# ---- 2) 小兵也用速度积分，不再直接 move_toward ----
# 直接改 position 会让速度方向每一帧硬拐，看着就是"贴着图折线走"。
# 改成"想要的朝向 + 速度趋近"，转向就有了弧度。
p2 = "scripts/game.gd"
g = io.open(p2, encoding="utf-8").read()
a2 = ('\t\tvar hold := hero.position + away.normalized() * 72.0\n'
      '\t\tc.face_to(hero.position.x - c.position.x)\n'
      '\t\tvar dd := c.position.distance_to(hero.position)\n'
      '\t\tif c.position.distance_to(hold) > 5.0 and dd > Balance.CREEP_ATK_RANGE:\n'
      '\t\t\tc.position = c.position.move_toward(hold, Balance.SPEED["creep"] * delta)')
b2 = ('\t\tvar hold := hero.position + away.normalized() * 72.0\n'
      '\t\tc.face_to(hero.position.x - c.position.x)\n'
      '\t\tvar dd := c.position.distance_to(hero.position)\n'
      '\t\tif c.position.distance_to(hold) > 5.0 and dd > Balance.CREEP_ATK_RANGE:\n'
      '\t\t\t# 走速度而不是 move_toward：直接改位置等于零转向半径，\n'
      '\t\t\t# 每一帧都在硬拐，看起来就是"贴图沿折线滑行"。\n'
      '\t\t\tvar cv: Vector2 = c.get_meta("vel", Vector2.ZERO)\n'
      '\t\t\tvar want_dir: Vector2 = (hold - c.position).normalized()\n'
      '\t\t\tcv = cv.lerp(want_dir * float(Balance.SPEED["creep"]), clampf(delta * 6.5, 0.0, 1.0))\n'
      '\t\t\tc.set_meta("vel", cv)\n'
      '\t\t\tc.position += cv * delta')
assert a2 in g
g = g.replace(a2, b2)
io.open(p2, "w", encoding="utf-8").write(g)
print("creep velocity smoothing")
