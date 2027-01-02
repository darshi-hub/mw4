shader_type canvas_item;

// WebGL2-safe hyperrealistic tactical Bodycam lens post-process shader.
// Uses filter_linear (no mipmap dependency) for rock-solid Compatibility rendering.
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D lens_dirt_tex : source_color, repeat_disable, filter_linear;

uniform float time_sec = 0.0;
uniform float fisheye_strength = 0.14;
uniform float ca_strength = 0.0045;
uniform float grain_strength = 0.032;
uniform float vignette_strength = 0.56;
uniform float exposure_mult = 1.0;
uniform float damage_amount = 0.0;
uniform float suppression_amount = 0.0;
uniform float flash_white = 0.0;
uniform float nvg_amount = 0.0;
uniform float quality_level = 2.0; // 2=HIGH, 1=MED, 0=PERF

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec2 distort_uv(vec2 uv, float k) {
	vec2 p = uv * 2.0 - 1.0;
	// Subtle slight vertical FOV stretch like real wide-angle Axon Flex / GoPro chest lens
	float r2 = dot(p, p);
	p *= 1.0 + k * r2;
	// Slightly zoom inward so distorted edges don't clip black borders
	p /= (1.0 + k * 0.85);
	return p * 0.5 + 0.5;
}

vec3 aces_approx(vec3 x) {
	const float a = 2.51;
	const float b = 0.03;
	const float c = 2.43;
	const float d = 0.59;
	const float e = 0.14;
	return clamp((x * (a * x + b)) / (x * (c * x + d) + e), 0.0, 1.0);
}

void fragment() {
	vec2 base_uv = SCREEN_UV;
	vec2 uv = distort_uv(base_uv, fisheye_strength);
	float edge_mask = step(0.0, uv.x) * step(uv.x, 1.0) * step(0.0, uv.y) * step(uv.y, 1.0);
	vec2 centered = base_uv - vec2(0.5);
	float r = length(centered);

	// Dynamic radial chromatic aberration (intensifies near lens rim & under impact/suppression)
	float ca = ca_strength * (0.4 + r * 2.2) + damage_amount * 0.010 + suppression_amount * 0.006;
	vec2 dir = normalize(centered + vec2(1e-5)) * ca;
	vec3 col;
	col.r = texture(screen_texture, clamp(uv + dir, 0.001, 0.999)).r;
	col.g = texture(screen_texture, clamp(uv, 0.001, 0.999)).g;
	col.b = texture(screen_texture, clamp(uv - dir, 0.001, 0.999)).b;

	// Lightweight micro-bloom / edge halation (HIGH/MED only)
	if (quality_level >= 0.5) {
		float o = 0.0038 + r * 0.004;
		vec3 bsum = texture(screen_texture, clamp(uv + vec2(o, o), 0.001, 0.999)).rgb
		          + texture(screen_texture, clamp(uv + vec2(-o, o), 0.001, 0.999)).rgb
		          + texture(screen_texture, clamp(uv + vec2(o, -o), 0.001, 0.999)).rgb
		          + texture(screen_texture, clamp(uv + vec2(-o, -o), 0.001, 0.999)).rgb;
		vec3 bavg = bsum * 0.25;
		float blum = max(0.0, dot(bavg, vec3(0.299, 0.587, 0.114)) - 0.56);
		col += bavg * blum * 0.52;

		// Slight bodycam lens optical edge softening
		if (quality_level >= 1.5) {
			float blur_amt = smoothstep(0.32, 0.72, r) * 0.34;
			col = mix(col, bavg, blur_amt);
		}
	}

	// Bodycam auto-exposure adaptation & gritty tactical color grading
	col *= exposure_mult;
	float luma = dot(col, vec3(0.299, 0.587, 0.114));

	// Rain/dirt caught on lens near bright headlights, sky, muzzle flashes
	float dirt = texture(lens_dirt_tex, base_uv).r;
	col += vec3(0.92, 0.95, 1.0) * dirt * clamp(luma - 0.22, 0.0, 1.0) * 0.28;

	// Desaturated overcast military film look (slightly olive/slate shadows, cool overcast highlights)
	float sat = mix(0.76, 0.32, clamp(damage_amount * 0.9 + suppression_amount * 0.5, 0.0, 1.0));
	col = mix(vec3(luma), col, sat);
	// Split toning
	col *= mix(vec3(0.93, 0.97, 0.96), vec3(1.03, 1.01, 0.98), smoothstep(0.18, 0.75, luma));
	// Crisp contrast curve + subtle filmic toe
	col = pow(max(col, vec3(0.0)), vec3(1.06));
	col = aces_approx(col * 1.12);

	// CMOS high-ISO sensor noise (boosts naturally in darker shadow areas!)
	float shadow_boost = mix(1.45, 0.55, clamp(luma * 1.4, 0.0, 1.0));
	float n = (hash12(base_uv * 920.0 + vec2(fract(time_sec * 17.3) * 191.0, fract(time_sec * 23.7) * 313.0)) - 0.5);
	col += vec3(n) * grain_strength * shadow_boost;

	// Very faint CMOS rolling horizontal scanline texture
	float scan = sin(base_uv.y * 540.0 + time_sec * 18.0) * 0.008;
	col += vec3(scan);

	// Damage crimson tunnel pulse + suppression darkening
	float pulse = 0.65 + 0.35 * sin(time_sec * 8.5);
	float edge_dmg = smoothstep(0.24, 0.72, r) * damage_amount * pulse;
	col = mix(col, vec3(0.48, 0.04, 0.03), clamp(edge_dmg * 0.78, 0.0, 0.80));

	// Optical lens barrel vignetting + rounded bodycam housing corner clip
	float vig = smoothstep(0.84, 0.30, r * (1.0 + suppression_amount * 0.35 + damage_amount * 0.25));
	col *= mix(1.0 - vignette_strength, 1.0, vig);
	col *= edge_mask;

	// PVS-31 Night Vision Goggles (green phosphor tube amplification + reticle vignette)
	if (nvg_amount > 0.01) {
		float nl = clamp(dot(col, vec3(0.299, 0.587, 0.114)) * 2.15 + 0.04, 0.0, 1.0);
		float nvg_grain = (hash12(base_uv * 640.0 + vec2(fract(time_sec * 31.1) * 211.0, fract(time_sec * 19.3) * 149.0)) - 0.5) * 0.10;
		vec3 nvg_col = vec3(nl * 0.22, pow(nl, 0.85) * 1.18 + nvg_grain, nl * 0.30);
		float tube_mask = smoothstep(0.68, 0.44, r);
		nvg_col *= mix(0.22, 1.0, tube_mask);
		col = mix(col, nvg_col, clamp(nvg_amount, 0.0, 1.0));
	}

	// Flashbang blinding white-out afterimage
	col = mix(col, vec3(0.98, 0.99, 1.0), clamp(flash_white, 0.0, 1.0));

	COLOR = vec4(col, 1.0);
}
