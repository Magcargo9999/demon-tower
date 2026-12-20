shader_type spatial;
render_mode cull_disabled, diffuse_burley;
// 넘어가는 마도서 한 장: 앞면·뒷면 그림이 다르다. 뒷면은 좌우를 뒤집어 읽는다.
uniform sampler2D front_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D back_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D front_mat : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D back_mat : filter_linear_mipmap_anisotropic, repeat_disable;

void fragment() {
	vec2 uv = FRONT_FACING ? UV : vec2(1.0 - UV.x, UV.y);
	vec4 a = FRONT_FACING ? texture(front_tex, uv) : texture(back_tex, uv);
	vec4 m = FRONT_FACING ? texture(front_mat, uv) : texture(back_mat, uv);
	ALBEDO = a.rgb;
	METALLIC = m.r * 0.8;
	ROUGHNESS = clamp(m.g, 0.1, 1.0);
	EMISSION = a.rgb * m.r * 0.35;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
