shader_type canvas_item;
// 单位着色器：程序化动作 + 描边 + 轮廓光 + 受击闪白。
//
// 【为什么不是逐帧】贴图只有一帧静态 PNG，AI 出多帧一致性不可靠、重绘成本极高。
// 走实时变形更稳，而且更"跟手"——变形量由速度、攻击、受击实时驱动，
// 单位走多快、打多重，身体就有多大反应。
//
// 【轴心】脚底。Sprite2D 的 UV(0,0) 在贴图左上，所以 UV.y=1 是脚。
//
// 【这一版把"腿"单独拆出来了】
// 上一版只有整体压缩 / 剪切 / 旋转——三个都是仿射变换，读起来就是"一块板在动"。
// 真正的迈步是"脚往一边、髋往另一边、肩再回一点"的 S 形弯曲，
// 而 Sprite2D 只有一个 quad（4 个顶点），vertex 里根本画不出曲线。
// 所以弯曲改到 fragment：按 UV.y 重映射采样坐标，等于让贴图自己按身体高度弯过去。
// 这比拆成"腿/躯干两个 Sprite"好：没有接缝、没有双重描边、仍然只有一次 draw call。
//
// 变形分工：
//   vertex   : 纵向压缩（锚脚底）+ 绕脚底旋转（前倾 / 挥砍）
//   fragment : 沿身高的水平位移 —— 腿摆、膝甩、上身反向跟随
//
// 注意：Godot 4 的 fragment 里不能 return，只能走 if/else 赋值。

uniform float half_h = 64.0;                        // 贴图一半高度（局部空间）
uniform float aspect = 1.0;                         // 贴图宽/高：糖霜结晶按像素取格，非正方图不还原会拉长
uniform float lean : hint_range(-1.7, 1.7) = 0.0;   // 前倾 / 挥砍 / 倒地（弧度），绕脚底转
uniform float squash : hint_range(0.5, 1.7) = 1.0;  // 纵向压缩比
uniform float flash : hint_range(0.0, 1.5) = 0.0;   // 受击闪白

// 沿身高的水平位移（单位：贴图像素，正值 = 往贴图右）
uniform float bend : hint_range(-40.0, 40.0) = 0.0;   // 脚摆幅度
uniform float knee : hint_range(-40.0, 40.0) = 0.0;   // 小腿额外甩动
uniform float hip : hint_range(0.3, 0.95) = 0.70;     // 髋线，UV.y（0=头顶 1=脚）
uniform float arm : hint_range(-40.0, 40.0) = 0.0;    // 手臂/武器甩动，只作用于上半身

uniform vec4 outline_color : source_color = vec4(0.035, 0.045, 0.035, 1.0);
uniform float width : hint_range(0.0, 6.0) = 1.6;
uniform float strength : hint_range(0.0, 1.0) = 0.85;

// 光源方向（屏幕空间，指向光源）。默认左上，和场上那几盏暖灯一致
uniform vec2 light_dir = vec2(-0.55, -0.85);
uniform vec4 rim_color : source_color = vec4(1.0, 0.86, 0.62, 1.0);
// 队伍色调。必须走 uniform 而不是 Sprite2D.modulate：
// 本着色器最后一句是 COLOR = outc，等于把 modulate 整条链冲掉，
// 所以 _sprite.modulate 在这里从来就没起过作用（敌人和主角一直同色，只是没人发现）。
// 允许 >1：贴图是绿的，要压成紫就得把绿通道乘到 0.4 并抬蓝。
uniform vec3 tint = vec3(1.0, 1.0, 1.0);
uniform float rim_width : hint_range(0.0, 12.0) = 3.2;
uniform float rim_strength : hint_range(0.0, 1.5) = 0.0;
uniform float foot_floor : hint_range(-0.5, 1.0) = 0.0;

// 遮挡透视：被身前的大单位（石像）挡住时，主角要能被"看穿"。
// 同样只能走 uniform —— 结尾 COLOR = outc 会把 Sprite2D.modulate 整条冲掉，
// 所以任何透明度、染色都必须在这里做。
uniform float fade : hint_range(0.0, 1.0) = 1.0;

// 糖霜标记（nova 挂上，stone 引爆）：把敌人染成粉白糖壳，边缘结晶发亮。
// 和受击闪白区分开——闪白是暖白一瞬，糖霜是持续几秒的粉白+结晶点。
uniform float sugar : hint_range(0.0, 1.0) = 0.0;

void vertex() {
	float foot_y = half_h;

	// 1) 纵向压缩：脚底不动，整个人往上缩
	VERTEX.y = foot_y - (foot_y - VERTEX.y) * squash;

	// 2) 绕脚底旋转
	vec2 piv = vec2(0.0, foot_y);
	vec2 p = VERTEX - piv;
	float s = sin(lean);
	float c = cos(lean);
	VERTEX = vec2(p.x * c - p.y * s, p.x * s + p.y * c) + piv;
}

// 按身体高度求水平位移（贴图像素 → UV）
float sway(float sy) {
	float dx = 0.0;
	if (sy > hip) {
		// 髋线以下：腿。越靠脚摆幅越大，二次项让它是弧线而不是直线
		float t = (sy - hip) / max(1.0 - hip, 0.001);
		dx = bend * (0.25 * t + 0.75 * t * t) + knee * t * t * t;
	} else {
		// 髋线以上：上身反向跟随（重心守恒，人不会像根杆子一起晃）
		float t = 1.0 - sy / max(hip, 0.001);
		dx = -bend * 0.40 * t * t + arm * t;
	}
	return dx;
}

void fragment() {
	// UV 是跨过变形的 quad 线性插值的，所以 UV.y 直接就是"身体上的位置"
	float sy = UV.y;
	vec2 wuv = vec2(UV.x - sway(sy) * TEXTURE_PIXEL_SIZE.x, sy);

	vec4 outc;
	if (wuv.x < 0.0 || wuv.x > 1.0) {
		// 弯出去的部分：这一侧没有像素了
		outc = vec4(0.0);
	} else {
		vec4 c = texture(TEXTURE, wuv);
		c.rgb *= tint;
		outc = c;

		if (c.a < 0.10) {
			vec2 px = TEXTURE_PIXEL_SIZE * width;
			float a = 0.0;
			a = max(a, texture(TEXTURE, wuv + vec2(px.x, 0.0)).a);
			a = max(a, texture(TEXTURE, wuv - vec2(px.x, 0.0)).a);
			a = max(a, texture(TEXTURE, wuv + vec2(0.0, px.y)).a);
			a = max(a, texture(TEXTURE, wuv - vec2(0.0, px.y)).a);
			a = max(a, texture(TEXTURE, wuv + px * 0.72).a);
			a = max(a, texture(TEXTURE, wuv - px * 0.72).a);
			a = max(a, texture(TEXTURE, wuv + vec2(px.x, -px.y) * 0.72).a);
			a = max(a, texture(TEXTURE, wuv + vec2(-px.x, px.y) * 0.72).a);

			if (a > 0.45) {
				outc = vec4(outline_color.rgb, a * strength);
			}
		} else if (rim_strength > 0.001) {
			// 往光源方向探一步：那边是透明的，说明这里正好是"迎光的那条边"
			vec2 d = normalize(light_dir) * TEXTURE_PIXEL_SIZE * rim_width;
			float there = texture(TEXTURE, wuv + d).a;
			float rim = clamp(c.a - there, 0.0, 1.0);
			outc.rgb = mix(c.rgb, rim_color.rgb, rim * rim_strength);
			outc.rgb += rim_color.rgb * rim * rim_strength * 0.35;
		}

		// 脚底压暗：只作用在有像素的地方，按 UV.y 往下渐暗
		if (foot_floor > 0.001 && outc.a > 0.05) {
			float k = smoothstep(0.62, 1.0, sy);
			outc.rgb *= 1.0 - k * foot_floor;
		}
	}

	// 受击闪白：走着色器而不是 modulate，因为 modulate 只能乘、永远闪不到纯白
	// 但不能闪到接近纯白：暗描边还是黑的，主体一白就变成"白色剪纸"，
	// 玩家第一反应是贴图坏了。0.55 是"亮了一下"和"变成剪影"的分界线。
	if (flash > 0.001) {
		outc.rgb = mix(outc.rgb, vec3(1.0, 0.95, 0.88), clamp(flash, 0.0, 1.0) * 0.55);
	}

	// 糖霜：粉白糖壳覆盖 + 结晶亮点。要点是"还能看出是什么怪"——
	// 只往粉白混 40%，不洗成纯白；再撒几粒细结晶高光，读作裹了层糖霜。
	if (sugar > 0.001 && outc.a > 0.05) {
		// 只混 0.40：再高就把怪洗成白剪纸，看不出原本是哪种敌人。
		// 糖霜是"裹了一层"不是"换了个模型"，原图的明暗必须留着。
		outc.rgb = mix(outc.rgb, vec3(1.0, 0.80, 0.88), 0.40 * sugar);
		// 结晶亮点：按贴图像素切成约 9px 的小格、每格取中心一颗软亮点。
		// 旧版是 9x13 的格子直接整格刷白：小兵身上还行，到了 420px 的 Boss
		// 就是一块块 30px 的白色方块，像贴图漏了没加载。
		// 必须乘 aspect 还原像素比例，否则非正方形贴图会拉成长条。
		vec2 px = wuv * vec2(aspect, 1.0) * (half_h * 2.0 / 9.0);
		vec2 g = floor(px);
		float h = fract(sin(dot(g, vec2(12.9898, 78.233))) * 43758.5453);
		if (h > 0.88) {
			vec2 f = fract(px) - 0.5;
			float spark = smoothstep(0.40, 0.06, length(f));
			outc.rgb = mix(outc.rgb, vec3(1.0, 0.99, 1.0), spark * 0.70 * sugar);
		}
	}

	// 透视时不要"整体调淡变鬼影"：透明度降一半的同时把不透明部分压向剪影色，
	// 保留轮廓光那一圈最亮，读起来是"隔着东西也能看见自己的形状"。
	vec3 col = outc.rgb;
	float a_out = outc.a;
	if (fade < 0.999) {
		a_out = outc.a * fade;
		// 被看穿的部分压成偏冷的剪影，避免半透明时颜色糊成一团脏色
		col = mix(col, vec3(0.55, 0.72, 0.95), 0.45);
	}

	COLOR = vec4(col, a_out);
}
