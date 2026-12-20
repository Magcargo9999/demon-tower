shader_type canvas_item;
render_mode unshaded, blend_add;
// 바닥을 기는 옅은 안개. 무대 아래쪽이 비어 보이지 않게 한다.
uniform float time = 0.0;
uniform vec4 tone : source_color = vec4(0.42, 0.3, 0.5, 1.0);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = p * 2.03 + vec2(7.1, 3.3);
		a *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 p = UV * vec2(5.0, 2.6);
	float n = fbm(p + vec2(time * 0.045, time * 0.012)) * fbm(p * 1.7 - vec2(time * 0.03, 0.0));
	float band = smoothstep(0.25, 0.8, UV.y) * smoothstep(1.0, 0.9, UV.y);
	float side = smoothstep(0.0, 0.2, UV.x) * smoothstep(1.0, 0.8, UV.x);
	COLOR = vec4(tone.rgb, 1.0) * smoothstep(0.12, 0.5, n) * band * side * 0.55;
}
