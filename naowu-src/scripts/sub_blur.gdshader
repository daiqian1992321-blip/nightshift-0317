shader_type canvas_item;
// 字幕条后面的画面：模糊并压暗一点，字幕条本身半透明叠在上面
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float amount = 4.0;
uniform float dark = 0.55;
void fragment() {
	vec4 c = vec4(0.0);
	float tot = 0.0;
	for (int x = -3; x <= 3; x++) {
		for (int y = -2; y <= 2; y++) {
			vec2 o = vec2(float(x), float(y)) * SCREEN_PIXEL_SIZE * amount * 2.5;
			float w = 1.0 - length(vec2(float(x), float(y))) / 4.5;
			c += textureLod(screen_tex, SCREEN_UV + o, 2.0) * w;
			tot += w;
		}
	}
	COLOR = vec4((c / tot).rgb * dark, 1.0);
}
