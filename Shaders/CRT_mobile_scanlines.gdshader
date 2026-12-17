shader_type canvas_item;
render_mode unshaded;

// Ultra-lightweight CRT scanlines + brightness + vignette shader for mobile (including low-end GPUs).
// Uses filter_nearest with exact 1:1 SCREEN_UV (1 texel fetch per pixel, zero warp/roll/noise/sin/pow)
// so scenes keep their exact neon brightness boost (2.7x-4.0x) and crisp scanlines at minimal GPU cost.
uniform sampler2D SCREEN_TEXTURE : hint_screen_texture, filter_nearest;

// Inherited automatically from each scene's existing CRT ShaderMaterial parameters:
uniform float brightness = 2.7;
uniform float grille_opacity : hint_range(0.0, 1.0) = 0.2;
uniform float scanlines_opacity : hint_range(0.0, 1.0) = 0.0;
uniform float vignette_intensity = 0.4;
uniform float vignette_opacity : hint_range(0.0, 1.0) = 0.5;
// Compatibility uniform animated by GameManager.play_glitch_effect() on death/transitions.
uniform float aberration : hint_range(-1.0, 1.0) = 0.0;

// Mobile scanline density (240 divides 720p/1440p cleanly with no moire).
uniform float mobile_scanline_count : hint_range(60.0, 480.0) = 240.0;

void fragment() {
	// Normal gameplay: single 1:1 nearest texture read.
	// Death/phase glitch (aberration != 0): fast 2-tap Red/Cyan split.
	vec3 col;
	if (abs(aberration) > 0.05) {
		vec2 shift = vec2(aberration * 0.1, 0.0);
		col.r = texture(SCREEN_TEXTURE, SCREEN_UV + shift).r;
		col.gb = texture(SCREEN_TEXTURE, SCREEN_UV - shift).gb;
	} else {
		col = texture(SCREEN_TEXTURE, SCREEN_UV).rgb;
	}

	// Clamp before scaling to prevent Inf/NaN from overlapping additive effects,
	// then apply the scene's neon brightness boost just like CRT.gdshader.
	col = clamp(col, vec3(0.0), vec3(10.0));
	col = clamp(col * brightness, vec3(0.0), vec3(1.0));

	// Fast triangle-wave horizontal scanlines via fract/abs (zero sin()).
	float scan_strength = clamp(max(grille_opacity, scanlines_opacity) * 1.15, 0.0, 0.55);
	float wave = abs(fract(SCREEN_UV.y * mobile_scanline_count) - 0.5) * 2.0;
	float scan = mix(1.0 - scan_strength, 1.0, smoothstep(0.25, 0.75, wave));

	// Fast corner vignette using only multiplies (zero pow() / sqrt()).
	vec2 v = SCREEN_UV * (1.0 - SCREEN_UV);
	float edge = clamp(1.0 - v.x * v.y * 16.0, 0.0, 1.0);
	float vig = 1.0 - edge * edge * clamp(vignette_intensity * vignette_opacity * 2.2, 0.0, 0.85);

	COLOR = vec4(col * (scan * vig), 1.0);
}
