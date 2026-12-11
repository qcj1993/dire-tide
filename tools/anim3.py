import io

p = "scripts/game.gd"
s = io.open(p, encoding="utf-8").read()
orig = s

# ---------------------------------------------------------------- 1) 主角移动：加惯性
a = ("\tif _joy.length() > 0.06:\n"
     "\t\thero.position += _joy * Balance.SPEED[\"hero\"] * delta\n"
     "\t\thero.face_to(_joy.x)")
b = ("\t# 移动要有惯性。以前是 position += 摇杆 * 速度，零加速零减速，\n"
     "\t# 结果角色像被鼠标拖着走的贴图，看不出\"在走路\"。\n"
     "\t# 现在：推杆 0.12s 到全速，松手 0.1s 滑停，转向也跟着速度走。\n"
     "\tvar want_vel: Vector2 = _joy * Balance.SPEED[\"hero\"]\n"
     "\tif _joy.length() > 0.06:\n"
     "\t\t_hero_vel = _hero_vel.lerp(want_vel, clampf(delta * 9.0, 0.0, 1.0))\n"
     "\telse:\n"
     "\t\t_hero_vel = _hero_vel.lerp(Vector2.ZERO, clampf(delta * 11.0, 0.0, 1.0))\n"
     "\tif _hero_vel.length() > 2.0:\n"
     "\t\thero.position += _hero_vel * delta\n"
     "\t\thero.face_to(_hero_vel.x)")
assert a in s
s = s.replace(a, b)

a2 = "var _joy := Vector2.ZERO"
b2 = ("var _joy := Vector2.ZERO\n"
      "var _hero_vel := Vector2.ZERO     # 主角当前速度（带惯性），不直接用摇杆值")
assert a2 in s
s = s.replace(a2, b2)

# ---------------------------------------------------------------- 2) 普攻加挥砍
a = ("\t_atk_cd = Balance.HERO_ATK_CD\n"
     "\thero.face_to(tgt.position.x - hero.position.x)\n"
     "\thero.pulse(0.8)\n"
     "\t_fire(hero, tgt)")
b = ("\t_atk_cd = Balance.HERO_ATK_CD\n"
     "\thero.face_to(tgt.position.x - hero.position.x)\n"
     "\t# 拉弓 → 甩出去：普攻是全场最高频的动作，没有这一段就是\"站着发光\"\n"
     "\thero.swing(1.0)\n"
     "\t_fire(hero, tgt)")
assert a in s
s = s.replace(a, b)

# ---------------------------------------------------------------- 3) 小兵攻击加挥砍
a = ("\t\t\tif float(c.get_meta(\"atk\")) <= 0.0 and dd <= Balance.CREEP_ATK_RANGE:\n"
     "\t\t\t\tc.set_meta(\"atk\", Balance.CREEP_ATK_CD)\n"
     "\t\t\t\t_damage_hero(Balance.CREEP_ATK_DMG, c.position)")
b = ("\t\t\tif float(c.get_meta(\"atk\")) <= 0.0 and dd <= Balance.CREEP_ATK_RANGE:\n"
     "\t\t\t\tc.set_meta(\"atk\", Balance.CREEP_ATK_CD)\n"
     "\t\t\t\tc.swing(0.65)\n"
     "\t\t\t\t_damage_hero(Balance.CREEP_ATK_DMG, c.position)")
assert a in s
s = s.replace(a, b)

# ---------------------------------------------------------------- 4) 技能也带一个起手
a = ("\tvar dir := Vector2(hero.facing, 0.0)\n"
     "\thero.pulse(1.2)")
b = ("\tvar dir := Vector2(hero.facing, 0.0)\n"
     "\t# 施法也要有身体动作：先往后沉一下再前送，配合 SkillFx 的 0.2s 前摇\n"
     "\thero.swing(0.85)")
assert a in s
s = s.replace(a, b)

assert s != orig
io.open(p, "w", encoding="utf-8").write(s)
print("game.gd: inertia + swing wired")
