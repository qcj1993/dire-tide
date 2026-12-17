shader_type canvas_item;
render_mode unshaded;
// 屏幕后期：对比度 / 冷暖分离 / 软辉光 / 暗角 / 细颗粒。
//
// 放在 HUD 之下的独立 CanvasLayer（layer 5）里：
// 只调世界画面，血条、技能键、糖铺保持原色，不被暗角一起吃暗。
// 走 BackBufferCopy(VIEWPORT) 取屏幕纹理，gl_compatibility / iOS 都能跑。

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;

uniform float contrast : hint_range(0.8, 1.5) = 1.09;
uniform float saturation : hint_range(0.5, 1.6) = 1.04;
uniform float vignette : hint_range(0.0, 1.0) = 0.46;
uniform float bloom : hint_range(0.0, 1.5) = 0.42;
uniform float bloom_threshold : hint_range(0.2, 1.0) = 0.62;
uniform float grain : hint_range(0.0, 0.08) = 0.014;
uniform vec3 shadow_tint : source_color = vec3(0.90, 0.98, 1.07);
uniform vec3 highlight_tint : source_color = vec3(1.04, 1.01, 0.96);
// 安全区在视口 UV 里的内缩（左/上/右/下）。桌面端和未刘海设备是 0。
// 刘海横屏时可用画面偏在一侧，暗角必须对齐安全区，不能拿整块屏硬拉成居中。
uniform vec4 safe_insets = vec4(0.0);

float luma(vec3 c) {
	return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

// 辉光只认亮度，不认"某个通道很亮"：
// 宴席红桌布的 R 很高但整体并不亮，按通道取阈值会把整张桌布烧成霓虹灯。
vec3 bright(vec3 s) {
	float l = luma(s);
	return s * smoothstep(bloom_threshold, bloom_threshold + 0.22, l);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 px = SCREEN_PIXEL_SIZE;
	vec3 col = texture(screen_tex, uv).rgb;

	// 软辉光：亮部（火焰、糖浆、技能特效、熔糖石像的裂缝）向周围溢出一圈。
	// 两档半径：近圈 5px 收锐光，远圈 13px 铺柔雾。
	vec3 b = vec3(0.0);
	b += bright(texture(screen_tex, uv + px * vec2( 5.0,  0.0)).rgb);
	b += bright(texture(screen_tex, uv + px * vec2(-5.0,  0.0)).rgb);
	b += bright(texture(screen_tex, uv + px * vec2( 0.0,  5.0)).rgb);
	b += bright(texture(screen_tex, uv + px * vec2( 0.0, -5.0)).rgb);
	b += bright(texture(screen_tex, uv + px * vec2( 3.5,  3.5)).rgb) * 0.7;
	b += bright(texture(screen_tex, uv + px * vec2(-3.5,  3.5)).rgb) * 0.7;
	b += bright(texture(screen_tex, uv + px * vec2( 3.5, -3.5)).rgb) * 0.7;
	b += bright(texture(screen_tex, uv + px * vec2(-3.5, -3.5)).rgb) * 0.7;
	b += bright(texture(screen_tex, uv + px * vec2( 13.0,  2.0)).rgb) * 0.45;
	b += bright(texture(screen_tex, uv + px * vec2(-13.0, -2.0)).rgb) * 0.45;
	b += bright(texture(screen_tex, uv + px * vec2( 2.0, -13.0)).rgb) * 0.45;
	b += bright(texture(screen_tex, uv + px * vec2(-2.0,  13.0)).rgb) * 0.45;
	col += b * bloom * 0.20;

	// 对比度 + 饱和度
	col = max(col, vec3(0.0));
	float l = luma(col);
	col = mix(vec3(l), col, saturation);
	col = (col - 0.38) * contrast + 0.38;
	col = max(col, vec3(0.0));

	// 冷暖分离：暗部偏冷（夜）、亮部偏暖（火光/糖浆），只动色相不压亮度
	float t = smoothstep(0.08, 0.72, l);
	col *= mix(shadow_tint, highlight_tint, t);

	// 暗角：把坐标归一化到"安全区"（桌面端 insets=0 就等于整屏）。
	// 横屏刘海设备上安全区偏向一侧，暗角跟着可用区居中收角，
	// 刘海那条侧边只自然延续边缘衰减，不会把可用区一侧额外压黑。
	vec2 s0 = safe_insets.xy;
	vec2 s1 = vec2(1.0) - safe_insets.zw;
	vec2 sc = (s0 + s1) * 0.5;
	vec2 ss = max(s1 - s0, vec2(0.02));
	vec2 d = (uv - sc) / ss;
	// 按安全区自身的物理宽高比把椭圆拉回屏幕比例，圆角才和窗口圆角贴合
	d.x *= (px.y / px.x) * (ss.x / ss.y);
	float v = smoothstep(0.40, 1.00, length(d));
	col = mix(col, col * vec3(0.62, 0.73, 0.79), v * vignette);

	// 细颗粒：打散大面积平涂的"塑料感"，强度很低，只在大片暗部才看得出来
	float n = fract(sin(dot(uv * vec2(1280.0, 720.0) + fract(TIME) * 37.0, vec2(12.9898, 78.233))) * 43758.5453);
	col += (n - 0.5) * grain * (1.0 - smoothstep(0.45, 0.95, l));

	COLOR = vec4(max(col, vec3(0.0)), 1.0);
}
