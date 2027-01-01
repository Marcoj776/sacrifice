shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 base_color : source_color = vec4(0.32, 0.34, 0.38, 1.0);
uniform vec4 alt_color : source_color = vec4(0.28, 0.30, 0.34, 1.0);
uniform vec4 minor_line_color : source_color = vec4(0.42, 0.45, 0.50, 1.0);
uniform vec4 major_line_color : source_color = vec4(0.56, 0.60, 0.68, 1.0);
uniform float minor_step = 2.0;
uniform float major_step = 10.0;
uniform float arena_half_extent = 36.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 tile_idx = floor(world_pos.xz / minor_step);
	float checker = mod(tile_idx.x + tile_idx.y, 2.0);
	vec3 col = mix(base_color.rgb, alt_color.rgb, checker);

	// Subtle distance vignette from arena center so spatial orientation reads well.
	float edge_t = clamp(length(world_pos.xz) / (arena_half_extent * 1.25), 0.0, 1.0);
	col = mix(col, col * 0.78, edge_t);

	// Anti-aliased-like thin grid lines compatible with GL Compatibility / WebGL2.
	vec2 minor_uv = abs(fract(world_pos.xz / minor_step - 0.5) - 0.5) * minor_step;
	float minor_dist = min(minor_uv.x, minor_uv.y);
	float minor_mask = 1.0 - smoothstep(0.03, 0.075, minor_dist);

	vec2 major_uv = abs(fract(world_pos.xz / major_step - 0.5) - 0.5) * major_step;
	float major_dist = min(major_uv.x, major_uv.y);
	float major_mask = 1.0 - smoothstep(0.05, 0.12, major_dist);

	// Subtle center lane guideline (Z-axis leading between altars).
	float center_lane = 1.0 - smoothstep(0.08, 0.18, abs(world_pos.x));

	col = mix(col, minor_line_color.rgb, minor_mask * 0.55);
	col = mix(col, major_line_color.rgb, major_mask * 0.85);
	col = mix(col, vec3(0.45, 0.62, 0.78), center_lane * 0.25);

	ALBEDO = col;
	ROUGHNESS = 0.88;
	METALLIC = 0.05;
}
