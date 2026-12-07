shader_type canvas_item;
// 近视模糊：对下面已经画好的画面做模糊（含贴片文字）
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float amount = 0.0;
void fragment() {
	vec4 c = vec4(0.0);
	float tot = 0.0;
	for (int x = -3; x <= 3; x++) {
		for (int y = -3; y <= 3; y++) {
			vec2 o = vec2(float(x), float(y)) * SCREEN_PIXEL_SIZE * amount * 2.2;
			float w = 1.0 - length(vec2(float(x), float(y))) / 5.0;
			c += textureLod(screen_tex, SCREEN_UV + o, 1.5) * w;
			tot += w;
		}
	}
	COLOR = c / tot;
}
