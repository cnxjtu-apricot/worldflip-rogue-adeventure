shader_type canvas_item;
render_mode unshaded;

uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform float phase = 0.0;

float band(float offset, float width) {
	float relative = offset / width;
	return exp(-relative * relative);
}

void fragment() {
	vec2 cells = vec2(44.0, 46.0);
	vec2 p = ((floor(UV * cells) + 0.5) / cells - 0.5) * vec2(88.0, 92.0);
	vec2 arc = (p + vec2(5.0, 0.0)) / vec2(1.12, 1.36);
	float angle = atan(arc.y, arc.x);
	float forward = smoothstep(-0.46, 0.56, cos(angle));
	float radius = length(arc);
	float texture_break = 0.76 + 0.24 * sin(angle * 15.0 - phase * 13.0);
	float front = band(radius - 20.0, 3.8) * forward;
	float wash = band(radius - 18.0, 9.0) * forward;
	float rim = band(radius - 26.0, 1.4) * forward * texture_break;
	float air = abs(p.y) - (15.0 + max(0.0, -p.x) * 0.28);
	float wake = band(air, 1.65);
	wake *= smoothstep(-42.0, -18.0, p.x) * (1.0 - smoothstep(-14.0, 8.0, p.x));
	wake *= 0.65 + 0.35 * cos(p.x * 0.55 + phase * 26.0);
	float light = 0.76 * front + 0.36 * wash + 0.60 * rim + 0.62 * wake;
	vec3 aqua = vec3(0.38, 0.79, 0.99);
	vec3 ice = vec3(0.93, 0.98, 1.0);
	COLOR = vec4(mix(aqua, ice, clamp(front + rim * 0.55, 0.0, 1.0)), clamp(light * intensity, 0.0, 1.0));
}
