shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;
// 하우스 트럼프·봉투·마도서 재질. tools/make_cards.py가 구운 세 장(바탕·재질·노멀)을 읽는다.
// 재질 텍스처: R 금속(금박) G 거칠기 B 홀로(무지개 포일) A 빛남.
// 금박은 가짜 주변 반사(어두운 방 + 위쪽 등불)로 광택을 내고, 실제 조명은 엔진이 더한다.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D mat_tex : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float normal_depth = 1.2;
uniform float env_strength = 1.0;
uniform float holo_strength = 1.0;
uniform float gild = 0.0;          // 금박 승격 카드: 테두리가 빛남
uniform float glow = 0.0;          // 뒤집기 전 예고 빛
uniform vec4 glow_col : source_color = vec4(1.0, 0.75, 0.35, 1.0);
uniform float cut = -1.0;          // 봉투 띠를 칼로 그은 정도(0~1)
uniform float dim = 0.0;
uniform vec3 key_dir = vec3(0.25, 1.0, 0.35);

vec3 studio(vec3 r) {
	vec3 k = normalize(key_dir);
	float up = r.y * 0.5 + 0.5;
	vec3 c = mix(vec3(0.05, 0.03, 0.03), vec3(0.32, 0.20, 0.12), smoothstep(0.25, 0.95, up));
	c += vec3(1.6, 1.25, 0.85) * smoothstep(0.86, 0.985, dot(r, k));            // 위 등불
	c += vec3(0.55, 0.18, 0.10) * smoothstep(0.9, 1.0, dot(r, normalize(vec3(-0.9, 0.25, 0.2)))); // 촛불
	c += vec3(0.25, 0.22, 0.35) * smoothstep(0.92, 1.0, dot(r, normalize(vec3(0.7, 0.3, -0.6))));  // 뒤쪽 테두리 빛
	return c;
}

vec3 rainbow(float t) {
	return 0.5 + 0.5 * cos(6.28318 * (t + vec3(0.0, 0.33, 0.67)));
}

void fragment() {
	vec4 a = texture(albedo_tex, UV);
	vec4 m = texture(mat_tex, UV);
	vec3 nm = texture(normal_tex, UV).rgb * 2.0 - 1.0;
	nm.xy *= normal_depth;
	vec3 n = normalize(TANGENT * nm.x + BINORMAL * nm.y + NORMAL * nm.z);
	vec3 r = reflect(-VIEW, n);
	vec3 rw = normalize((INV_VIEW_MATRIX * vec4(r, 0.0)).xyz);
	vec3 nw = normalize((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float metal = m.r;
	float fres = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = a.rgb * (1.0 - dim);
	METALLIC = metal * 0.85;
	ROUGHNESS = clamp(m.g, 0.05, 1.0);
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = normal_depth;
	vec3 e = a.rgb * studio(rw) * metal * env_strength;
	float hue = dot(nw, vec3(0.9, 0.4, 0.7)) * 1.6 + dot(rw, vec3(0.3, 0.8, -0.4)) + UV.x * 0.8 + UV.y * 0.6;
	e += rainbow(hue) * m.b * holo_strength * (0.18 + 0.5 * fres) * (0.6 + 0.4 * metal);
	e += a.rgb * m.a * 0.9;
	vec2 eg = min(UV, 1.0 - UV);
	float rim = 1.0 - smoothstep(0.0, 0.07, min(eg.x * 1.4, eg.y));
	e += glow_col.rgb * glow * (0.25 + rim * 1.4);
	e += vec3(1.0, 0.8, 0.4) * gild * rim * 0.6 * (0.6 + 0.4 * fres);
	if (cut >= 0.0) {
		float line = 1.0 - smoothstep(0.0, 0.12, abs(UV.y - 0.5));
		e += vec3(1.6, 1.1, 0.5) * line * step(UV.x, cut) * 0.8;
		e += vec3(3.0, 2.2, 1.2) * line * (1.0 - smoothstep(0.0, 0.03, abs(UV.x - cut)));
	}
	EMISSION = e * (1.0 - dim);
	ALPHA = a.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
