shader_type canvas_item;
// 雾视：边缘起雾，随 amount 向中间漫进来
uniform float amount = 0.0;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
void fragment() {
	vec2 uv = UV;
	float t = TIME * 0.12;
	float n = noise(uv * 6.0 + vec2(t, -t)) * 0.5 + noise(uv * 13.0 - vec2(t * 1.7, t)) * 0.3 + noise(uv * 29.0 + t) * 0.2;
	float edge = length((uv - 0.5) * vec2(1.6, 1.2));
	float reach = mix(1.25, 0.25, amount);
	float a = smoothstep(reach - 0.35, reach + 0.15, edge + n * 0.35) * amount;
	COLOR = vec4(vec3(0.72, 0.8, 0.82) * (0.7 + n * 0.4), clamp(a, 0.0, 0.92));
}
