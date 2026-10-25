shader_type canvas_item;
uniform int stage = 0;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
varying vec4 vertex_color;
void vertex() { vertex_color = COLOR; }

vec3 level_color(int level, float lightness) {
	vec3 base = level == 1 ? vec3(1.0,0.77,0.08) : (level == 2 ? vec3(0.27,1.0,0.19) : vec3(0.91,1.0,1.0));
	return mix(base*0.46, base, smoothstep(0.04,0.5,lightness));
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	// The exact original crop is vertical: its broad pivot is at the top.
	float amount = 1.0-smoothstep(progress-0.018,progress+0.018,UV.y);
	if (progress <= 0.0) amount = 0.0;
	if (progress >= 1.0) amount = 1.0;
	vec3 base = stage == 0 ? tex.rgb : level_color(stage,tex.r);
	vec3 next = level_color(min(stage+1,3),tex.r);
	vec3 tint = mix(base,next,amount);
	float edge = (1.0-smoothstep(0.0,0.035,abs(UV.y-progress)))*step(0.001,progress)*step(progress,0.999);
	tint = mix(tint,vec3(1.0),edge*0.85);
	COLOR = vec4(tint,tex.a)*vertex_color;
}
