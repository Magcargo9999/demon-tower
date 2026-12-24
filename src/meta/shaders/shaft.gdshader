shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// 위에서 탑으로 떨어지는 등불 빛기둥(더하기 합성). mode 1 = 둥근 빛망울(먼지·불꽃 테).

uniform sampler2D noise_tex : filter_linear, repeat_enable;
uniform vec4 col : source_color = vec4(1.0, 0.75, 0.53, 1.0);
uniform float strength = 0.12;
uniform int mode = 0;

void fragment() {
	float v;
	if (mode == 0) {
		float half = mix(0.10, 0.5, UV.y);                      // 위는 좁고 아래는 넓다
		float x = abs(UV.x - 0.5) / half;
		v = (1.0 - smoothstep(0.35, 1.0, x)) * (1.0 - smoothstep(0.55, 1.0, UV.y)) * smoothstep(0.0, 0.08, UV.y + 0.05);
		float st = texture(noise_tex, vec2((UV.x - 0.5) / half * 0.35 + 0.5, TIME * 0.01)).b;
		v *= 0.5 + 0.8 * st;
	} else {
		float d = length(UV - 0.5) * 2.0;
		v = exp(-d * d * 3.2);
	}
	ALBEDO = col.rgb * v * strength;
	ALPHA = 1.0;
}
