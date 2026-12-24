shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;
// 밀랍 계약 봉투. foil.gdshader와 같은 세 장(바탕·재질·노멀)을 읽는다.
// part 0 = 앞판(뚜껑 자리는 V로 비운다), 1 = 뚜껑(위 모서리를 경첩 삼아 젖혀진다, 안쪽은 핏빛 안감),
// 2 = 뒤판(안쪽은 안감), 3 = 밀랍 아래쪽 반(봉투에 남는다), 4 = 밀랍 위쪽 반(뚜껑 끝을 따라간다).

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D mat_tex : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float normal_depth = 1.5;
uniform float env_strength = 1.0;
uniform int part = 0;
uniform float apex_v = 0.52;         // 뚜껑 꼭짓점 높이(UV)
uniform vec2 size = vec2(3.82, 2.6);
uniform float open = 0.0;            // 뚜껑이 젖혀진 각(라디안, 0 닫힘 ~ 3.3 활짝)
uniform float crack = 0.0;           // 밀랍에 금이 간 정도(0~1, 1이면 둘로 갈라짐)
uniform float dim = 0.0;
uniform float glow = 0.0;            // 속에서 새는 빛
uniform vec4 glow_col : source_color = vec4(1.0, 0.75, 0.35, 1.0);
uniform vec3 key_dir = vec3(0.25, 1.0, 0.35);

// 뚜껑 아래 모서리(V)의 높이
float tri(float u) {
	return apex_v * (1.0 - abs(u * 2.0 - 1.0));
}

// 밀랍이 갈라지는 금(밀랍 그림 안의 높이)
float wjag(float u) {
	return 0.5 + 0.034 * sin(u * 23.0 + 0.6) + 0.02 * sin(u * 57.0 + 2.1) + 0.012 * sin(u * 131.0) + 0.05 * (u - 0.5);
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

void vertex() {
	if (part == 1 || part == 4) {
		// 뚜껑은 끝(밀랍)을 잡아 올리니 끝이 먼저 들리며 살짝 휜다. 다 젖혀지면 다시 펴진다.
		float hy = size.y * 0.5;
		float s = max(hy - VERTEX.y, 0.0);                    // 경첩에서 이 점까지의 길이
		float len = apex_v * size.y;
		float lift = VERTEX.z;                               // 뚜껑 면에서 떠 있는 높이(밀랍)
		float k = mix(0.62, 1.0, smoothstep(1.5, 3.0, open));
		float a = open * k;
		float b = open * (1.0 - k) / len;
		float th = a + b * s;
		float y;
		float z;
		if (abs(b) < 0.0005) {
			y = hy - s * cos(a);
			z = s * sin(a);
		} else {
			y = hy - (sin(th) - sin(a)) / b;
			z = (cos(a) - cos(th)) / b;
		}
		// 닫혔을 때는 앞판 위에 얹히고, 젖혀지면 뒤판 위 모서리에 이어진다
		float zb = mix(0.012, -0.034, smoothstep(0.2, 1.5, open));
		vec3 n = vec3(0.0, sin(th), cos(th));
		VERTEX = vec3(VERTEX.x, y, z + zb) + n * lift;
		NORMAL = n;
		BINORMAL = vec3(0.0, cos(th), -sin(th)) * sign(BINORMAL.y + 0.0001);
	}
}

void fragment() {
	if (part == 0 && UV.y < tri(UV.x) - 0.004) {
		discard;
	}
	if (part == 1 && UV.y > tri(UV.x)) {
		discard;
	}
	if (part == 3 && UV.y < wjag(UV.x)) {
		discard;
	}
	if (part == 4 && UV.y >= wjag(UV.x)) {
		discard;
	}
	vec2 uv = UV;
	bool wax = part >= 3;
	bool inner = (part == 2 && FRONT_FACING) || (part == 1 && !FRONT_FACING);
	bool outer_back = part == 2 && !FRONT_FACING;
	vec4 a = texture(albedo_tex, uv);
	vec4 m = texture(mat_tex, uv);
	vec3 nt = texture(normal_tex, uv).rgb;
	float alpha = a.a;
	float opened = smoothstep(0.06, 0.9, open);
	if (outer_back) {                                         // 뒤판 바깥: 무늬 없는 종이
		a = textureLod(albedo_tex, vec2(1.0 - uv.x, uv.y) * 0.4 + 0.3, 5.0);
		m = vec4(0.0, 0.86, 0.0, 0.0);
		nt = vec3(0.5, 0.5, 1.0);
	}
	if (inner) {                                              // 안감: 핏빛 바탕에 금 마름모
		vec2 p = uv * size;
		float l1 = abs(fract((p.x + p.y) / 0.21) - 0.5);
		float l2 = abs(fract((p.x - p.y) / 0.21) - 0.5);
		float fw = fwidth(p.x + p.y) / 0.21;
		float lat = 1.0 - smoothstep(0.035, 0.045 + fw * 1.5, min(l1, l2));
		float deep = part == 2 ? smoothstep(0.0, 0.8, uv.y) : 0.0;  // 봉투 속은 아래로 갈수록 어둡다
		vec3 base = mix(vec3(0.34, 0.03, 0.06), vec3(0.07, 0.008, 0.016), deep);
		a.rgb = mix(base, vec3(0.86, 0.62, 0.26) * (1.0 - 0.7 * deep), lat * 0.7);
		m = vec4(lat * 0.8, mix(0.62, 0.3, lat), 0.0, 0.0);
		nt = vec3(0.5, 0.5, 1.0);
	}
	if (wax && !FRONT_FACING) {                               // 젖혀진 뚜껑 끝에 붙은 밀랍의 뒷면: 무늬 없이 어둡다
		a.rgb *= 0.45;
		m = vec4(0.0, 0.5, 0.0, 0.0);
		nt = vec3(0.5, 0.5, 1.0);
	}
	vec3 nm = nt * 2.0 - 1.0;
	nm.xy *= normal_depth;
	vec3 n = normalize(TANGENT * nm.x + BINORMAL * nm.y + NORMAL * nm.z);
	vec3 r = reflect(-VIEW, n);
	vec3 rw = normalize((INV_VIEW_MATRIX * vec4(r, 0.0)).xyz);
	float metal = m.r;
	vec3 e = vec3(0.0);
	if (part == 0) {
		float d = uv.y - tri(uv.x);                           // V 모서리에서 아래로 떨어진 거리
		float shade = (1.0 - smoothstep(0.0, 0.05, d)) * 0.5 * (1.0 - opened);
		a.rgb *= 1.0 - shade;                                // 닫힌 뚜껑이 드리우는 그늘
		float lip = (1.0 - smoothstep(0.0, 0.006, d)) * opened;
		a.rgb = mix(a.rgb, a.rgb * 1.7 + 0.02, lip * 0.6);    // 열리면 드러나는 종이 단면
		float near = 1.0 - smoothstep(0.0, 0.16, d);
		e += glow_col.rgb * glow * near * near * opened * 0.55;
	} else if (part == 1 && !inner) {
		float d = tri(uv.x) - uv.y;
		float near = 1.0 - smoothstep(0.0, 0.05, d);
		e += glow_col.rgb * glow * near * near * smoothstep(0.02, 0.5, open) * (1.0 - smoothstep(0.9, 1.6, open)) * 0.5;
	} else if (inner) {
		float fall = part == 2 ? 1.0 - smoothstep(0.0, 0.62, uv.y) : 0.45;
		float g = min(glow, 1.3);
		e += glow_col.rgb * g * fall * opened * 0.22;
		e += a.rgb * glow_col.rgb * g * opened * 0.5;
	}
	if (wax) {
		float d = abs(uv.y - wjag(uv.x));
		float span = 1.0 - smoothstep(crack * 0.56, crack * 0.56 + 0.03, abs(uv.x - 0.5));
		float line = (1.0 - smoothstep(0.0, 0.008 + 0.016 * crack, d)) * span * step(0.001, crack);
		a.rgb = mix(a.rgb, vec3(0.03, 0.0, 0.0), line * 0.9 * (1.0 - step(0.999, crack)));
		e += glow_col.rgb * glow * line * 3.0;                // 금 사이로 새는 빛
		float tip = (1.0 - smoothstep(0.0, 0.05, abs(abs(uv.x - 0.5) - crack * 0.56))) * (1.0 - smoothstep(0.0, 0.03, d));
		e += vec3(2.6, 2.0, 1.4) * tip * step(0.02, crack) * step(crack, 0.98);
		float lipw = (1.0 - smoothstep(0.0, 0.022, d)) * step(0.999, crack);
		a.rgb = mix(a.rgb, a.rgb * 1.5 + 0.06, lipw * 0.55);  // 갈라진 단면
	}
	ALBEDO = a.rgb * (1.0 - dim);
	METALLIC = metal * 0.85;
	ROUGHNESS = clamp(m.g, 0.05, 1.0);
	NORMAL_MAP = nt;
	NORMAL_MAP_DEPTH = normal_depth;
	e += a.rgb * studio(rw) * metal * env_strength;
	e += a.rgb * m.a * 0.9;
	EMISSION = e * (1.0 - dim);
	ALPHA = alpha;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
