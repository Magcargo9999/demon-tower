shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_opaque, diffuse_lambert, specular_disabled;
// 테이블 위에 세운 유닛 그림: 노멀맵으로 등불 빛을 받고, 발을 붙인 채 숨을 쉰다.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_disable;
uniform float flip = 1.0;
uniform float phase = 0.0;
uniform float breath_amp = 0.022;
uniform float breath_speed = 2.2;
uniform float lift = 0.35;               // 어두운 곳에서도 그림이 죽지 않게 더하는 자기 빛
uniform vec4 tint : source_color = vec4(1.0);

void vertex() {
	// 네모의 아래(발)는 그대로, 위로 갈수록 숨에 맞춰 늘고 줄고 살짝 기운다
	float h = UV.y;                                            // 0 위, 1 아래
	float b = sin(TIME * breath_speed + phase);
	VERTEX.y += (1.0 - h) * b * breath_amp * 2.0;
	VERTEX.x *= 1.0 - (1.0 - h) * b * breath_amp * 0.5;
	VERTEX.x += (1.0 - h) * sin(TIME * breath_speed * 0.5 + phase) * breath_amp * 0.6;
}

void fragment() {
	vec2 uv = UV;
	uv.x = mix(1.0 - uv.x, uv.x, step(0.0, flip));
	vec4 a = texture(albedo_tex, uv);
	ALBEDO = a.rgb * tint.rgb;
	vec3 n = texture(normal_tex, uv).rgb;
	n.x = mix(1.0 - n.x, n.x, step(0.0, flip));
	NORMAL_MAP = n;
	NORMAL_MAP_DEPTH = 1.0;
	ROUGHNESS = 0.9;
	EMISSION = a.rgb * tint.rgb * lift;
	ALPHA = a.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
