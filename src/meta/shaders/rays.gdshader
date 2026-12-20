shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
// 쇼케이스 뒤 빛줄기·바닥 시길 불붙기(더하기 합성).
uniform vec4 col : source_color = vec4(1.0, 0.8, 0.4, 1.0);
uniform float strength = 1.0;
uniform float spin = 0.0;
uniform int mode = 0;               // 0 빛줄기, 1 시길 그림(mask_tex)
uniform sampler2D mask_tex : filter_linear_mipmap, repeat_disable;
uniform float reveal = 1.0;         // 시길이 돌며 타오르는 정도

void fragment() {
	vec2 p = UV - 0.5;
	float d = length(p) * 2.0;
	float ang = atan(p.y, p.x);
	float v;
	if (mode == 0) {
		float rays = pow(abs(sin(ang * 9.0 + spin)), 6.0) * 0.8 + pow(abs(sin(ang * 5.0 - spin * 0.7)), 10.0);
		v = rays * (1.0 - smoothstep(0.05, 1.0, d)) + (1.0 - smoothstep(0.0, 0.35, d)) * 0.6;
	} else {
		float sweep = fract((ang / 6.28318) + 0.25);
		float on = step(sweep, reveal);
		float edge = 1.0 - smoothstep(0.0, 0.04, abs(sweep - reveal));
		v = texture(mask_tex, UV).r * (on * 0.9 + edge * 2.5 * step(reveal, 0.999));
	}
	ALBEDO = col.rgb * v * strength;
	ALPHA = 1.0;
}
