shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
// 72악마 실루엣: 그림의 윤곽만 빌려 검은 안개로 그린다. 가장자리가 일렁이고, 위로 연기 가닥이 피어오르고,
// 발치는 안개에 풀린다. 해금한 악마는 눈 자리에 은은한 빛이 든다(eye_on).

uniform sampler2D shape_tex : filter_linear_mipmap, repeat_disable;
uniform sampler2D noise_tex : filter_linear, repeat_enable;
uniform vec4 col : source_color = vec4(0.02, 0.012, 0.035, 1.0);
uniform float density = 0.9;
uniform float seed = 0.0;
uniform float pad = 1.4;                 // 네모가 그림보다 이만큼 크다(연기가 번질 자리)
uniform float flip = 1.0;
uniform int eye_n = 0;
uniform vec4 eye[2];                     // 그림 안 비율 xy, 반지름, 안 씀
uniform float eye_on = 0.0;
uniform vec4 eye_col : source_color = vec4(1.0, 0.72, 0.36, 1.0);

float shape(vec2 uv, float lod) {
	if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
		return 0.0;
	}
	return textureLod(shape_tex, uv, lod).a;
}

void fragment() {
	vec2 uv = (UV - 0.5) * pad + 0.5;
	uv.x = mix(1.0 - uv.x, uv.x, step(0.0, flip));
	float t = TIME;
	vec2 n1 = texture(noise_tex, uv * 0.55 + vec2(seed, seed * 0.37 + t * 0.012)).rg - 0.5;
	vec2 n2 = texture(noise_tex, uv * 1.3 + vec2(-t * 0.02, seed + t * 0.016)).rg - 0.5;
	vec2 w = uv + n1 * 0.045 + n2 * 0.016;
	float core = shape(w, 2.2);
	core = smoothstep(0.12, 0.72, core);
	// 위로 피어오르는 연기 가닥: 아래쪽 윤곽을 끌어올려 줄기 노이즈로 끊는다
	float wis = 0.0;
	for (int i = 1; i <= 6; i++) {
		float fi = float(i);
		vec2 o = vec2(n1.x * 0.02 * fi, 0.022 * fi);
		wis += shape(w + o, 3.6) * (1.0 - fi / 7.0);
	}
	float stem = texture(noise_tex, vec2((uv.x + n1.x * 0.12) * 0.55 + seed, uv.y * 0.35 + t * 0.03)).b;
	wis = wis * 0.27 * smoothstep(0.3, 0.9, stem) * smoothstep(-0.16, 0.1, uv.y);
	float d = max(core, clamp(wis, 0.0, 1.0) * 0.8);
	float turb = texture(noise_tex, uv * 0.9 + vec2(t * 0.01, -t * 0.022)).r;
	d *= mix(0.72, 1.0, turb);
	d *= smoothstep(1.02, 0.64, uv.y);                       // 발치는 풀린다
	vec3 c = col.rgb;
	float a = d * density;
	if (eye_on > 0.001) {
		float blink = 1.0 - smoothstep(0.985, 1.0, sin(t * 0.7 + seed * 5.0));
		float breath = 0.82 + 0.18 * sin(t * 1.3 + seed * 3.0);
		for (int i = 0; i < eye_n; i++) {
			vec2 e = eye[i].xy;
			vec2 dv = (uv - e) * vec2(1.0, 1.0);
			float r = eye[i].z;
			float g = exp(-dot(dv, dv) / (r * r));
			float halo = exp(-dot(dv, dv) / (r * r * 22.0)) * 0.30;
			float k = clamp((g * 1.6 + halo) * eye_on * blink * breath, 0.0, 1.0);
			c = mix(c, eye_col.rgb * (1.0 + g * 1.2), k);
			a = max(a, k);
		}
	}
	ALBEDO = c;
	ALPHA = clamp(a, 0.0, 1.0);
}
