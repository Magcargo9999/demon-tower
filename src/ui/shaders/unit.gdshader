shader_type canvas_item;
render_mode unshaded;
// 유닛 그림 한 장을 살아 움직이게 한다: 숨쉬기·기울기·찌그러짐(꼭짓점), 부위 흔들림·눈 깜빡임(UV),
// 노멀맵 조명(횃불·섬광), 피격 섬광, 소멸(먹물이 타들어 가듯), 테두리 빛.

uniform sampler2D normal_tex : filter_linear;
uniform float flip = 1.0;
uniform float anim_time = 0.0;
uniform float phase = 0.0;
uniform float breath_amp = 0.022;
uniform float breath_speed = 2.2;
uniform float lean = 0.0;
uniform vec2 squash = vec2(1.0, 1.0);
uniform float aspect = 1.0;            // 그림 가로/세로

uniform float flash = 0.0;
uniform vec4 flash_col : source_color = vec4(1.0);
uniform float dissolve = 0.0;
uniform vec4 burn_col : source_color = vec4(1.0, 0.55, 0.15, 1.0);
uniform vec4 rim_col : source_color = vec4(0.0);
uniform float outline = 0.0;
uniform vec4 outline_col : source_color = vec4(1.0, 0.85, 0.5, 1.0);
uniform float fade = 1.0;
uniform float sat = 1.0;               // 채도 배율(아군은 조금 올린다)

uniform float lit = 1.0;
uniform vec3 ambient = vec3(0.84, 0.83, 0.90);
uniform int light_n = 0;
uniform vec3 light_pos[8];
uniform vec3 light_col[8];

uniform int pin_n = 0;
uniform vec4 pin_a[4];   // 중심 xy, 반지름, 빠르기
uniform vec4 pin_b[4];   // 방향 xy, 세기, 종류(0 흔들림, 1 부풀기)
uniform int eye_n = 0;
uniform vec4 eye[2];     // 중심 xy, 반지름
uniform float blink = 0.0;
uniform float sharpen = 0.0;   // 작게 줄였을 때 흐려지는 잔장식을 또렷하게(언샤프, 색·형태는 그대로)
uniform float texel_k = 1.0;   // 화면 1px이 그림 몇 텍셀인지

varying vec2 wpos;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	float b = sin(anim_time * breath_speed + phase) * breath_amp;
	vec2 v = VERTEX;
	v.y *= squash.y * (1.0 + b);
	v.x *= squash.x * (1.0 - b * 0.6);
	v.x += lean * (-v.y);
	VERTEX = v;
	wpos = (MODEL_MATRIX * vec4(v, 0.0, 1.0)).xy;
}

void fragment() {
	vec4 tint = COLOR;
	vec2 uv = UV;
	for (int i = 0; i < pin_n; i++) {
		vec2 d = uv - pin_a[i].xy;
		d.y /= aspect;
		float w = smoothstep(pin_a[i].z, 0.0, length(d));
		w *= w;
		float s = sin(anim_time * pin_a[i].w + phase * 1.7 + float(i) * 2.1);
		if (pin_b[i].w > 0.5) {
			uv -= (uv - pin_a[i].xy) * w * pin_b[i].z * s * 4.0;
		} else {
			uv -= pin_b[i].xy * w * pin_b[i].z * s;
		}
	}
	vec4 c = texture(TEXTURE, uv);
	if (sharpen > 0.0 && c.a > 0.01) {
		vec2 o = TEXTURE_PIXEL_SIZE * texel_k;
		vec4 s1 = texture(TEXTURE, uv + vec2(o.x, 0.0));
		vec4 s2 = texture(TEXTURE, uv - vec2(o.x, 0.0));
		vec4 s3 = texture(TEXTURE, uv + vec2(0.0, o.y));
		vec4 s4 = texture(TEXTURE, uv - vec2(0.0, o.y));
		float wa = s1.a + s2.a + s3.a + s4.a;
		if (wa > 0.01) {
			vec3 blur = (s1.rgb * s1.a + s2.rgb * s2.a + s3.rgb * s3.a + s4.rgb * s4.a) / wa;
			c.rgb = clamp(c.rgb + (c.rgb - blur) * sharpen * min(1.0, wa * 0.25), 0.0, 1.0);
		}
	}
	// 눈 깜빡임: 위아래 눈꺼풀(눈 위쪽 살색)이 덮고 가운데 가는 줄만 남는다
	for (int i = 0; i < eye_n; i++) {
		if (blink <= 0.001) {
			break;
		}
		vec2 d = uv - eye[i].xy;
		d.y /= aspect;
		float r = eye[i].z;
		float inside = smoothstep(r * 1.9, r * 1.4, length(d));
		float open = (1.0 - blink) * r * 1.1;
		float lid = smoothstep(open - r * 0.15, open + r * 0.15, abs(d.y)) * step(r * 0.16 * blink, abs(d.y) + (1.0 - blink));
		vec4 skin = texture(TEXTURE, eye[i].xy + vec2(0.0, -r * 2.7 * aspect));
		c = mix(c, vec4(skin.rgb, c.a), inside * lid * step(0.5, skin.a));
	}
	vec3 n = texture(normal_tex, uv).rgb * 2.0 - 1.0;
	vec3 nrm = normalize(vec3(n.x * flip, -n.y, max(n.z, 0.05)));
	vec3 light = ambient;
	for (int i = 0; i < light_n; i++) {
		vec2 d = light_pos[i].xy - wpos;
		float att = clamp(1.0 - length(d) / light_pos[i].z, 0.0, 1.0);
		att *= att;
		float ndl = max(dot(nrm, normalize(vec3(d, 70.0))), 0.0);
		light += light_col[i] * att * (0.3 + 0.95 * ndl);
	}
	light += vec3(0.10, 0.11, 0.16) * max(dot(nrm, normalize(vec3(-0.45, -0.65, 0.6))), 0.0);
	// 원화의 색을 지킨다: 빛의 색은 옅게만 물들이고, 어느 색도 원래보다 밝아지지 않게 누른다.
	// 넘치는 빛은 색을 태우는 대신 흰 쪽으로 살짝 얹는다(타격 섬광).
	float ll = dot(light, vec3(0.3333));
	light = mix(vec3(ll), light, 0.38);
	float lm = max(light.r, max(light.g, light.b));
	float over = max(lm - 1.0, 0.0);
	light /= max(lm, 1.0);
	vec3 col = c.rgb * mix(vec3(1.0), light, lit);
	col += (vec3(1.0) - col) * clamp(over * 0.22, 0.0, 0.3) * lit;
	float rim = pow(1.0 - nrm.z, 2.0);
	col += rim_col.rgb * rim * rim_col.a * lit;
	if (sat != 1.0) {
		float lum = dot(col, vec3(0.299, 0.587, 0.114));
		col = clamp(mix(vec3(lum), col, sat), 0.0, 1.0);
	}
	col = mix(col, flash_col.rgb, flash);
	float a = c.a;
	if (dissolve > 0.001) {
		float nz = vnoise(uv * vec2(22.0, 22.0 / aspect) + phase) * 0.75 + (1.0 - uv.y) * 0.25;
		float edge = nz - dissolve * 1.12 + 0.06;
		a *= step(0.0, edge);
		col = mix(burn_col.rgb * 1.6, col, smoothstep(0.0, 0.09, edge));
	}
	if (outline > 0.001 && a < 0.5) {
		vec2 px = TEXTURE_PIXEL_SIZE * outline;
		float o = 0.0;
		for (int k = 0; k < 8; k++) {
			float ang = float(k) * 0.7853982;
			o = max(o, texture(TEXTURE, uv + vec2(cos(ang), sin(ang)) * px).a);
		}
		col = mix(col, outline_col.rgb, step(a, 0.5));
		a = max(a, o * outline_col.a);
	}
	COLOR = vec4(col, a * fade) * tint;
}
