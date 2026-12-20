shader_type canvas_item;
render_mode unshaded;
// 전장 후처리: 번짐 빛(블룸), 색 보정, 가장자리 어둠, 큰 타격 때 색 번짐, 필름 입자.
uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;
uniform float bloom = 0.6;
uniform float bloom_radius = 26.0;
uniform float threshold = 0.74;
uniform float aberration = 0.0;
uniform float vignette = 0.55;
uniform float flash = 0.0;
uniform vec4 flash_col : source_color = vec4(1.0);
uniform float frenzy = 0.0;
uniform float grain = 0.045;
uniform float saturation = 1.0;
uniform float contrast = 1.05;
uniform float dim = 0.0;
uniform float time = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 px = SCREEN_PIXEL_SIZE;
	vec2 dir = uv - vec2(0.5);
	vec3 c;
	c.r = texture(screen, uv + dir * aberration).r;
	c.g = texture(screen, uv).g;
	c.b = texture(screen, uv - dir * aberration).b;
	vec3 b = vec3(0.0);
	for (int i = 0; i < 18; i++) {
		float ang = float(i) * 2.39996;
		float r = sqrt((float(i) + 0.5) / 18.0) * bloom_radius;
		vec3 s = texture(screen, uv + vec2(cos(ang), sin(ang)) * r * px).rgb;
		b += max(s - vec3(threshold), vec3(0.0));
	}
	c += b / 18.0 * bloom * vec3(1.0, 0.88, 0.72) * 2.2;
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(vec3(l), c, saturation);
	c = (c - 0.5) * contrast + 0.5;
	// 그림자는 보랏빛으로, 밝은 곳은 따뜻하게
	c += vec3(0.035, 0.012, 0.06) * (1.0 - smoothstep(0.0, 0.45, l));
	c *= mix(vec3(1.0), vec3(1.05, 1.0, 0.93), smoothstep(0.4, 1.0, l));
	float v = smoothstep(0.25, 0.95, length(dir * vec2(1.0, 0.82)) * 1.25);
	c *= 1.0 - v * vignette;
	c = mix(c, vec3(0.75, 0.06, 0.04), v * frenzy * (0.3 + 0.12 * sin(time * 6.0)));
	c = mix(c, flash_col.rgb, flash);
	c *= 1.0 - dim;
	c += (hash(uv * vec2(1280.0, 720.0) + fract(time) * 91.7) - 0.5) * grain;
	COLOR = vec4(max(c, vec3(0.0)), 1.0);
}
