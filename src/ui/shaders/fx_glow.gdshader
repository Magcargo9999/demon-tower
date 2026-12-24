shader_type canvas_item;
render_mode unshaded;
// 전투 이펙트 빛 번짐: 도트 화면(위층·바닥층)에서 밝은 색만 골라 모양 그대로 번지게 한다.
// 연기·흙은 밝기 0.62 아래로 그려져 있어 빛나지 않는다. 320×180에서 돌고 전장이 크게 늘려 더하기로 얹는다.
uniform sampler2D top_tex : filter_linear, repeat_disable;
uniform sampler2D low_tex : filter_linear, repeat_disable;
uniform vec2 px = vec2(0.003125, 0.0055556);   // 이 화면(320×180) 한 칸
uniform float radius = 13.0;   // 번지는 반경(이 화면의 픽셀)

vec3 lit(sampler2D t, vec2 uv) {
	vec4 c = texture(t, uv);
	float m = max(c.r, max(c.g, c.b));
	return c.rgb * c.a * smoothstep(0.66, 0.95, m);
}

void fragment() {
	vec3 sum = vec3(0.0);
	float w = 0.0;
	for (int i = 0; i < 26; i++) {
		float k = (float(i) + 0.5) / 26.0;
		float a = float(i) * 2.39996;
		vec2 o = vec2(cos(a), sin(a)) * sqrt(k) * radius * px;
		float g = exp(-k * 2.6);
		sum += (lit(top_tex, UV + o) + lit(low_tex, UV + o) * 0.7) * g;
		w += g;
	}
	COLOR = vec4(sum / w, 1.0);
}
