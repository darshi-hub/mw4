shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

// Fake volumetric god-ray light shaft (WebGL2 Compatibility safe)
uniform vec4 ray_color : source_color = vec4(0.68, 0.78, 0.88, 0.14);
uniform float time_sec = 0.0;

void fragment() {
	float v_fade = smoothstep(0.0, 0.25, UV.y) * smoothstep(1.0, 0.10, UV.y);
	float edge_fade = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 1.8);
	float shimmer = 0.86 + 0.14 * sin(UV.y * 8.0 - time_sec * 0.45 + UV.x * 6.283);
	ALBEDO = ray_color.rgb * shimmer;
	ALPHA = ray_color.a * v_fade * edge_fade;
}
