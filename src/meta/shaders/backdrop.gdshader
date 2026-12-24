shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// 테이블 뒤의 방: 빛이 거의 없는 보랏빛 어둠에 달빛 안개 띠가 가로로 흐른다. 실루엣이 읽히도록 가운데가 조금 밝다.

uniform sampler2D noise_tex : filter_linear, repeat_enable;
uniform vec4 deep : source_color = vec4(0.027, 0.02, 0.05, 1.0);
uniform vec4 haze : source_color = vec4(0.30, 0.25, 0.40, 1.0);
uniform vec4 mist : source_color = vec4(0.35, 0.28, 0.47, 1.0);
uniform float band_y = 0.52;             // 안개 띠 높이(UV)
uniform float band_h = 0.30;
uniform float warm = 0.12;               // 가운데 뒤의 옅은 붉은 기

void fragment() {
	vec2 p = UV - vec2(0.5, band_y);
	float d = length(p * vec2(1.25, 2.2));
	vec3 c = mix(haze.rgb, deep.rgb, pow(clamp(d, 0.0, 1.0), 1.1));
	float t = TIME;
	float n = texture(noise_tex, UV * vec2(1.6, 0.9) + vec2(t * 0.004, 0.0)).r * 0.6
		+ texture(noise_tex, UV * vec2(3.1, 1.7) + vec2(-t * 0.006, t * 0.002)).g * 0.5;
	float band = pow(clamp(1.0 - abs(UV.y - band_y) / band_h, 0.0, 1.0), 1.4);
	c += mist.rgb * band * (0.22 + 0.78 * n) * 0.55;
	c *= 0.80 + 0.36 * texture(noise_tex, UV * 0.8 + vec2(0.3, t * 0.003)).g;
	c += vec3(0.54, 0.35, 0.44) * warm * exp(-dot(p * vec2(3.0, 3.4), p * vec2(3.0, 3.4)));
	ALBEDO = c;
}
