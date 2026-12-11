shader_type canvas_item;
// 单位描边 + 轮廓光（rim light）
//
// 两件事一起做，因为都是"和外界交界处"的像素，一次采样能省一半开销：
//   1) 描边：alpha 膨胀出 1~2px 暗轮廓，把角色从背景里"拔"出来
//   2) 轮廓光：在朝向光源那一侧的内缘加暖色，让角色有体积、有受光方向
//
// 暗场景下绿色怪物站在绿灰泥地上，只描边会像"纸片剪纸"；
// 加了 rim 之后才有"这个人是立体的"感觉。
//
// 注意：Godot 4 的 fragment 里不能用 return，只能走 if/else 赋值。

uniform vec4 outline_color : source_color = vec4(0.035, 0.045, 0.035, 1.0);
uniform float width : hint_range(0.0, 6.0) = 1.6;
uniform float strength : hint_range(0.0, 1.0) = 0.85;

// 光源方向（屏幕空间，指向光源）。默认左上，和场上那三盏暖灯一致
uniform vec2 light_dir = vec2(-0.55, -0.85);
uniform vec4 rim_color : source_color = vec4(1.0, 0.86, 0.62, 1.0);
uniform float rim_width : hint_range(0.0, 12.0) = 3.2;
uniform float rim_strength : hint_range(0.0, 1.5) = 0.0;
// 底部暗角：脚下的部位压暗，让人"踩在地上"而不是"浮着"
uniform float foot_floor : hint_range(-0.5, 1.0) = 0.0;

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	vec4 outc = c;

	if (c.a < 0.10) {
		vec2 px = TEXTURE_PIXEL_SIZE * width;
		float a = 0.0;
		a = max(a, texture(TEXTURE, UV + vec2(px.x, 0.0)).a);
		a = max(a, texture(TEXTURE, UV - vec2(px.x, 0.0)).a);
		a = max(a, texture(TEXTURE, UV + vec2(0.0, px.y)).a);
		a = max(a, texture(TEXTURE, UV - vec2(0.0, px.y)).a);
		a = max(a, texture(TEXTURE, UV + px * 0.72).a);
		a = max(a, texture(TEXTURE, UV - px * 0.72).a);
		a = max(a, texture(TEXTURE, UV + vec2(px.x, -px.y) * 0.72).a);
		a = max(a, texture(TEXTURE, UV + vec2(-px.x, px.y) * 0.72).a);

		if (a > 0.45) {
			outc = vec4(outline_color.rgb, a * strength);
		}
	} else if (rim_strength > 0.001) {
		// 往光源方向探一步：如果那边是透明的，说明这里正好是"迎光的那条边"
		vec2 d = normalize(light_dir) * TEXTURE_PIXEL_SIZE * rim_width;
		float there = texture(TEXTURE, UV + d).a;
		float rim = clamp(c.a - there, 0.0, 1.0);
		outc.rgb = mix(c.rgb, rim_color.rgb, rim * rim_strength);
		outc.rgb += rim_color.rgb * rim * rim_strength * 0.35;
	}

	// 脚底压暗：只作用在有像素的地方，按 UV.y 往下渐暗
	if (foot_floor > 0.001 && outc.a > 0.05) {
		float k = smoothstep(0.62, 1.0, UV.y);
		outc.rgb *= 1.0 - k * foot_floor;
	}

	COLOR = outc;
}
