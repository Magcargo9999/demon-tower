shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;
// 포일 카드팩. foil.gdshader와 같은 세 장(바탕·재질·노멀)을 읽고, 개봉선에서 몸통과 뜯는 띠로 갈라 그린다.
// part 0 = 앞판 몸통, 1 = 뜯는 띠(뜯긴 만큼 위로 말려 올라간다), 2 = 뒤판(안쪽은 은박).

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D mat_tex : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float normal_depth = 1.5;
uniform float env_strength = 1.0;
uniform float holo_strength = 1.0;
uniform int part = 0;
uniform float tear_v = 0.1465;       // 개봉선 높이(UV)
uniform float cut = 0.0;             // 뜯은 정도(0~1, 왼쪽에서 오른쪽)
uniform vec2 size = vec2(2.5, 4.0);
uniform float puff = 0.0;            // 속에서 밀어 올려 배가 부푸는 정도
uniform float dim = 0.0;
uniform float glow = 0.0;            // 찢긴 틈에서 새는 빛이 가장자리에 묻는 정도
uniform vec4 glow_col : source_color = vec4(1.0, 0.75, 0.35, 1.0);
uniform vec3 key_dir = vec3(0.25, 1.0, 0.35);

float jag(float u) {
	return 0.0046 * sin(u * 83.0) + 0.003 * sin(u * 197.0 + 1.3) + 0.0022 * sin(u * 31.0 + 0.7);
}

vec3 studio(vec3 r) {
	vec3 k = normalize(key_dir);
	float up = r.y * 0.5 + 0.5;
	vec3 c = mix(vec3(0.05, 0.03, 0.04), vec3(0.34, 0.24, 0.22), smoothstep(0.25, 0.95, up));
	c += vec3(1.6, 1.25, 0.85) * smoothstep(0.86, 0.985, dot(r, k));
	c += vec3(0.55, 0.18, 0.10) * smoothstep(0.9, 1.0, dot(r, normalize(vec3(-0.9, 0.25, 0.2))));
	c += vec3(0.25, 0.22, 0.38) * smoothstep(0.92, 1.0, dot(r, normalize(vec3(0.7, 0.3, -0.6))));
	return c;
}

vec3 rainbow(float t) {
	return 0.5 + 0.5 * cos(6.28318 * (t + vec3(0.0, 0.33, 0.67)));
}

void vertex() {
	if (part == 1) {
		// 뜯긴 띠는 스티커를 떼듯 앞으로 접혀, 찢는 손을 따라 오른쪽으로 끌려간다(은박 뒷면이 보인다)
		float d = max(cut - UV.x, 0.0) * size.x;              // 뜯긴 자리에서 이 점까지의 길이
		if (d > 0.0) {
			float hx = (cut - 0.5) * size.x;
			float rr = 0.11;
			float a = d / rr;
			if (a < PI) {
				VERTEX.x = hx - rr * sin(a);
				VERTEX.z += rr * (1.0 - cos(a));
			} else {
				float e = d - PI * rr;
				VERTEX.x = hx + e * 0.97;
				VERTEX.z += 2.0 * rr + e * 0.16;
				VERTEX.y += e * 0.22 - e * e * 0.13;
			}
		}
	} else if (part == 0) {
		float bx = 1.0 - pow(abs(UV.x * 2.0 - 1.0), 2.0);
		float by = 1.0 - pow(abs(UV.y * 2.0 - 1.0), 2.0);
		VERTEX.z += puff * bx * by;
	}
}

void fragment() {
	float edge = tear_v + jag(UV.x);
	if (part == 0 && UV.y < edge) {
		discard;
	}
	if (part == 1 && UV.y >= edge) {
		discard;
	}
	if (part == 2 && UV.y < tear_v - 0.012 + jag(UV.x * 1.31 + 2.0)) {
		discard;
	}
	vec2 uv = UV;
	bool inner = (part == 2 && FRONT_FACING) || (part == 1 && !FRONT_FACING);
	if (part == 2 && !FRONT_FACING) {
		uv.x = 1.0 - uv.x;
	}
	vec4 a = texture(albedo_tex, uv);
	vec4 m = texture(mat_tex, uv);
	vec3 nt = texture(normal_tex, uv).rgb;
	if (inner) {                                              // 뒤판 안쪽: 무늬 없는 은박, 입구에서 멀수록 어둡다
		float deep = part == 2 ? smoothstep(tear_v, tear_v + 0.22, UV.y) : 0.0;
		a.rgb = mix(vec3(0.62, 0.63, 0.68), vec3(0.10, 0.10, 0.13), deep);
		m = vec4(0.9, 0.32, 0.0, 0.0);
	}
	vec3 nm = nt * 2.0 - 1.0;
	nm.xy *= normal_depth;
	vec3 n = normalize(TANGENT * nm.x + BINORMAL * nm.y + NORMAL * nm.z);
	vec3 r = reflect(-VIEW, n);
	vec3 rw = normalize((INV_VIEW_MATRIX * vec4(r, 0.0)).xyz);
	vec3 nw = normalize((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float metal = m.r;
	float fres = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 3.0);
	// 찢긴 가장자리는 은빛 속살이 드러난다
	float torn = step(UV.x, cut);
	float lip = 0.0;
	if (part == 0) {
		lip = (1.0 - smoothstep(0.0, 0.007, UV.y - edge)) * torn;
	} else if (part == 1) {
		lip = (1.0 - smoothstep(0.0, 0.007, edge - UV.y)) * torn;
	}
	a.rgb = mix(a.rgb, vec3(0.78, 0.79, 0.84), lip * 0.85);
	ALBEDO = a.rgb * (1.0 - dim);
	METALLIC = metal * 0.85;
	ROUGHNESS = clamp(m.g, 0.05, 1.0);
	NORMAL_MAP = nt;
	NORMAL_MAP_DEPTH = normal_depth;
	vec3 e = a.rgb * studio(rw) * metal * env_strength;
	float hue = dot(nw, vec3(0.9, 0.4, 0.7)) * 1.6 + dot(rw, vec3(0.3, 0.8, -0.4)) + uv.x * 0.8 + uv.y * 0.6;
	e += rainbow(hue) * m.b * holo_strength * (0.18 + 0.5 * fres) * (0.6 + 0.4 * metal);
	e += a.rgb * m.a * 0.9;
	if (!inner) {                                             // 포일 위를 천천히 훑고 지나가는 빛 한 줄
		float sw = fract(TIME * 0.22) * 2.2 - 0.6;
		float band = exp(-pow((UV.x + UV.y * 0.4 - sw) / 0.07, 2.0));
		e += (a.rgb * 2.2 + vec3(0.25, 0.22, 0.2)) * band * 0.3 * metal;
	}
	// 틈에서 새는 빛: 입구 아래쪽 앞판에 번지고, 지금 찢고 있는 자리는 하얗게 탄다
	if (part != 2) {
		float near = 1.0 - smoothstep(0.0, 0.10, abs(UV.y - edge));
		e += glow_col.rgb * glow * near * near * torn * 0.5;
		float front = (1.0 - smoothstep(0.0, 0.035, abs(UV.x - cut))) * (1.0 - smoothstep(0.0, 0.03, abs(UV.y - edge)));
		e += vec3(3.0, 2.4, 1.6) * front * step(0.002, cut) * step(cut, 0.998);
	} else if (inner) {
		e += glow_col.rgb * glow * (1.0 - smoothstep(tear_v, tear_v + 0.3, UV.y)) * 1.3;
	}
	EMISSION = e * (1.0 - dim);
	ALPHA = a.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
