shader_type canvas_item;
// ADNEX's face in the HUD corner (Scripts/UI/adnex_face.gd, Scenes/UI/adnex_face.tscn).
// The sheet (Assets/Sprites/AdnexFace/adnex_face.png) is drawn in celeste shades on black,
// like the cinematics' feed pictures; this adds the neon halo around the bright pixels
// (a 5x5 neighbourhood, so each frame of the sheet keeps a 2 px black margin) and turns
// the colours to the arena's: a hue rotation in HSV, which keeps the saturation (the
// HUD's ui_hue_shift.gdshader keeps the brightness but washes out saturated colours).

// The arena's UI hue shift (GameManager.get_arena_ui_hue_shift(), set by the script):
// 0 = celeste, -60 = green, 180 = red, 120 = magenta
uniform float hue_shift_degrees = 0.0;
// Pushes the colours towards full saturation after the hue shift (set per arena by the
// script). The light shades (the visors' highlight) have little saturation: in arena 3's
// red they turned pale pink, almost white, and the face read as black and white.
uniform float saturation_boost : hint_range(0.0, 1.0) = 0.0;
// Gamma on the brightness (HSV value) after the hue shift: below 1 lifts the dark shades
// much more than the bright ones. Red carries about half the light of celeste or green, so
// in arena 3 the body and the teal lines went almost black.
uniform float value_gamma : hint_range(0.2, 1.0) = 1.0;
// Darkens the result by the sheet's brightness (its brightest channel) instead of by its
// colour (set per arena by the script; on in arena 3 only, see the end of fragment()).
uniform bool darken_by_brightness = false;
// Pixels brighter than this glow
uniform float lit_threshold = 0.5;
uniform vec4 glow_color : source_color = vec4(0.17, 1.0, 1.0, 1.0);
uniform float glow_strength : hint_range(0.0, 2.0) = 0.55;

vec3 rgb_to_hsv(vec3 c) {
	vec4 k = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, k.wz), vec4(c.gb, k.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + 1.0e-10)), d / (q.x + 1.0e-10), q.x);
}

vec3 hsv_to_rgb(vec3 c) {
	vec3 p = abs(fract(c.xxx + vec3(1.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0);
	return c.z * mix(vec3(1.0), clamp(p - 1.0, 0.0, 1.0), c.y);
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	vec3 col = tex.rgb * tex.a;

	// Halo: the lit pixels around, nearer ones count more
	float glow = 0.0;
	for (int y = -2; y <= 2; y++) {
		for (int x = -2; x <= 2; x++) {
			if (x == 0 && y == 0) {
				continue;
			}
			vec4 s = texture(TEXTURE, UV + vec2(float(x), float(y)) * TEXTURE_PIXEL_SIZE);
			float lit = step(lit_threshold, max(s.r, max(s.g, s.b)) * s.a);
			glow += lit / float(x * x + y * y);
		}
	}
	glow = clamp(glow / 4.0, 0.0, 1.0) * glow_strength;
	float own = max(col.r, max(col.g, col.b));
	col += glow_color.rgb * glow * (1.0 - own);

	if (hue_shift_degrees != 0.0 || saturation_boost > 0.0 || value_gamma != 1.0) {
		vec3 hsv = rgb_to_hsv(col);
		hsv.x = fract(hsv.x + hue_shift_degrees / 360.0);
		hsv.y = mix(hsv.y, 1.0, saturation_boost);
		hsv.z = pow(max(hsv.z, 0.0), value_gamma);
		col = hsv_to_rgb(hsv);
	}
	// fragment()'s COLOR already carries the sheet's colour, so this multiplies the face by
	// the sheet a second time: darker, the look the developer kept (a version without it,
	// tried on 2026-12-10, was much too bright). In red that kept only the sheet's red
	// channel, almost 0, so arena 3 darkens by the sheet's brightness instead: the same
	// shading in red.
	if (darken_by_brightness) {
		COLOR = vec4(col * max(COLOR.r, max(COLOR.g, COLOR.b)), COLOR.a);
	} else {
		COLOR = vec4(col, 1.0) * COLOR;
	}
}
