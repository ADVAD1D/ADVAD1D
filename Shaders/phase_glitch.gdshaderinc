// Phase-change glitch of arenas 1-3, a light version of arena 4's bursts
// (glitch_arena.gdshader): bands of the background slide sideways for a moment.
// Shared by main_grayscale.gdshader (the background, which also splits its colours) and
// the background_waves / background_clouds layers over it, so they slide with it
// (Scripts/Arena/background_waves.gd copies burst and burst_seed from the background).
// PhaseManager raises `burst` at every new phase, on PC only (never with
// mobile_mode_active or on web). At 0 the shaders skip it: one uniform check.
// Everything is in the texture's own pixels, so the slide keeps the pixel art crisp.

uniform float burst : hint_range(0.0, 1.0) = 0.0;
// New random bands whenever it changes (PhaseManager changes it several times per glitch)
uniform float burst_seed = 0.0;
// Band height and largest slide in texture pixels (the backgrounds are drawn at ~9.7 world
// units per texture pixel: 7 ~ the 64-unit bands of arena 4, 18 ~ its 180-unit slide)
uniform float glitch_band_height = 7.0;
uniform float glitch_max_shift = 18.0;

float glitch_hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

// Sideways slide of texture row `row`, in whole texture pixels (0 for most bands).
float glitch_shift(float row) {
	float band = floor(row / glitch_band_height);
	if (glitch_hash(vec2(band, burst_seed)) >= burst * 0.6) {
		return 0.0;
	}
	return floor((glitch_hash(vec2(burst_seed, band)) - 0.5) * 2.0 * glitch_max_shift * burst + 0.5);
}
