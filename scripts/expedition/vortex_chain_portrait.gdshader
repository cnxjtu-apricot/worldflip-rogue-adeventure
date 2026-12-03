shader_type canvas_item;
render_mode unshaded;

// The silhouette is the original cutin_skill_chain_history_icon/a atlas entry.
uniform sampler2D hex_mask : filter_nearest, repeat_disable;
uniform float charge : hint_range(0.0, 1.0) = 1.0;
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform float active_ring : hint_range(0.0, 1.0) = 1.0;
varying vec4 badge_modulate;

float mask_at(vec2 p, float scale) {
	vec2 uv = (p - 0.5) / scale + 0.5;
	if (any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) {
		return 0.0;
	}
	return texture(hex_mask, uv).a;
}

void vertex() {
	badge_modulate = COLOR;
}

void fragment() {
	float silhouette = mask_at(UV, 1.0);
	float ring = mask_at(UV, 0.94);
	float rim = mask_at(UV, 0.83);
	float inside = mask_at(UV, 0.77);
	float clock = fract(atan(UV.x - 0.5, 0.5 - UV.y) / TAU + 1.0);
	vec3 ring_color = mix(vec3(1.0, 0.58, 0.09), vec3(0.23, 1.0, 0.85), smoothstep(0.18, 0.70, charge));
	vec3 colored = mix(vec3(0.25, 0.27, 0.31), ring_color, step(clock, charge) * active_ring);
	vec3 portrait = texture(TEXTURE, clamp((UV - 0.5) * vec2(1.12, 1.26) + 0.5, vec2(0.0), vec2(1.0))).rgb;
	vec3 pixel = mix(vec3(0.075, 0.075, 0.09), colored, ring);
	pixel = mix(pixel, vec3(0.88, 0.93, 0.91), rim);
	pixel = mix(pixel, portrait, inside);
	COLOR = vec4(mix(pixel, vec3(1.0), flash), silhouette) * badge_modulate;
}
