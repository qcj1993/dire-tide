import io

# ---- telegraph：预警箭头要指着英雄，不能永远朝右 ----
p = "scripts/telegraph.gd"
s = io.open(p, encoding="utf-8").read()
a1 = 'var _kind := "slam"\nvar _done := false'
b1 = ('var _kind := "slam"\n'
      'var _done := false\n'
      'var _dir := Vector2.RIGHT      # 冲锋预警的箭头朝向：必须指着英雄，不能永远朝右')
assert a1 in s
s = s.replace(a1, b1)

a2 = ('static func warn(parent: Node, pos: Vector2, radius: float, dur: float,\n'
      '\t\tkind: String = "slam") -> Node2D:\n'
      '\tvar n := Telegraph.new()\n'
      '\tn._radius = radius\n'
      '\tn._dur = maxf(dur, 0.05)\n'
      '\tn._kind = kind')
b2 = ('static func warn(parent: Node, pos: Vector2, radius: float, dur: float,\n'
      '\t\tkind: String = "slam", dir: Vector2 = Vector2.RIGHT) -> Node2D:\n'
      '\tvar n := Telegraph.new()\n'
      '\tn._radius = radius\n'
      '\tn._dur = maxf(dur, 0.05)\n'
      '\tn._kind = kind\n'
      '\tif dir.length() > 0.01:\n'
      '\t\tn._dir = dir.normalized()')
assert a2 in s
s = s.replace(a2, b2)

a3 = ('\t\tif _kind == "charge":\n'
      '\t\t\tvar d := Vector2(1, 0)\n'
      '\t\t\tvar tip := d * r * 1.16\n'
      '\t\t\tdraw_line(Vector2.ZERO, tip, Color(col.r, col.g, col.b, 0.5), 3.0, true)\n'
      '\t\t\tdraw_colored_polygon(PackedVector2Array([\n'
      '\t\t\t\ttip + Vector2(14, 0), tip + Vector2(-8, -10), tip + Vector2(-8, 10),\n'
      '\t\t\t]), Color(col.r, col.g, col.b, 0.5))')
b3 = ('\t\tif _kind == "charge":\n'
      '\t\t\tvar d := _dir\n'
      '\t\t\tvar perp := Vector2(-d.y, d.x)\n'
      '\t\t\tvar tip := d * r * 1.16\n'
      '\t\t\tvar tone := Color(col.r, col.g, col.b, 0.55)\n'
      '\t\t\tdraw_line(Vector2.ZERO, tip, tone, 3.0, true)\n'
      '\t\t\tdraw_colored_polygon(PackedVector2Array([\n'
      '\t\t\t\ttip + d * 14.0, tip - d * 8.0 + perp * 10.0, tip - d * 8.0 - perp * 10.0,\n'
      '\t\t\t]), tone)')
assert a3 in s
s = s.replace(a3, b3)
io.open(p, "w", encoding="utf-8").write(s)
print("telegraph ok")

# ---- game.gd：信号多一个 dir ----
p2 = "scripts/game.gd"
g = io.open(p2, encoding="utf-8").read()
c1 = ('func _on_boss_telegraph(kind: String, pos: Vector2, radius: float, dur: float) -> void:\n'
      '\t# 前摇圈是"能不能躲开"的唯一信息来源，必须先出来\n'
      '\tTelegraph.warn(self, pos, radius, dur, kind)')
c2 = ('func _on_boss_telegraph(kind: String, pos: Vector2, radius: float, dur: float,\n'
      '\t\tdir: Vector2) -> void:\n'
      '\t# 前摇圈是"能不能躲开"的唯一信息来源，必须先出来\n'
      '\tTelegraph.warn(self, pos, radius, dur, kind, dir)')
assert c1 in g
g = g.replace(c1, c2)
io.open(p2, "w", encoding="utf-8").write(g)
print("game handler ok")
