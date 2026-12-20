shader_type canvas_item;
render_mode unshaded;
// 바닥에 눕힌 그림자: 그림의 실루엣만 어둡게.
uniform float strength = 0.42;
void fragment() {
	float a = texture(TEXTURE, UV).a;
	COLOR = vec4(0.03, 0.01, 0.06, a * strength * COLOR.a);
}
