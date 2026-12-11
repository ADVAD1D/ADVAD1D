shader_type canvas_item;

// Background of the "feed" cinematics: an animated ASCII sea behind the terminal window, in the
// same glyphs and pixel size as the feed (cells of 4x6 picture pixels, 1.5 game pixels each). Put
// it on a full-screen ColorRect (in a CanvasLayer under the scene, so wider screens are covered
// too). Every row_spacing cell rows there is a line of waves: each cell takes '_', '.', '-', '~'
// or '^' by the height of a swell travelling along the line (the classic _.-~^~-._ profile),
// so the line rolls. The swell is the same for every line, a bit ahead line by line, so the
// crests make diagonal bands; the far lines (top) are slower, shorter and flatter than the near
// ones (bottom). The time steps at frame_rate, like the feed.

// The feed's glyph sheet (Assets/Sprites/Feed/ascii_glyphs.png: ASCII from 32, 16 per row).
uniform sampler2D glyphs : filter_nearest;
uniform vec2 cell_size = vec2(4.0, 6.0);
// Game pixels per picture pixel.
uniform float pixel_size = 1.5;
uniform vec4 wave_color : source_color = vec4(0.169, 1.0, 1.0, 1.0);
// The same celeste, dimmed so the waves stay behind the window (1.0 = full celeste).
uniform float brightness = 0.55;
uniform float row_spacing = 2.0;
// How far each line's swell is ahead of the one above (radians): the slant of the crests.
uniform float line_phase = 0.7;
uniform float speed = 1.0;
uniform float frame_rate = 12.0;
// Game pixels from the top to the bottom of the sea, for the depth.
uniform float view_height = 300.0;
// A ripple from a touch (set by a script, ripple_time in seconds since it; below 0 = none):
// ripple_rings rings of bright waves spreading from ripple_center (game pixels in this rect) at
// ripple_speed, ripple_spacing apart, fading out over ripple_life. Between the lines of waves
// the rings draw '~', so they read as circles.
uniform vec2 ripple_center = vec2(0.0);
uniform float ripple_time = -1.0;
uniform float ripple_speed = 180.0;
uniform float ripple_rings = 3.0;
uniform float ripple_spacing = 24.0;
uniform float ripple_life = 3.2;
// Off: the space between the waves is opaque black (a background, as in the cinematics).
// On: it's see-through, so the waves can be laid over something (the pause menu's strip).
uniform bool transparent_background = false;

varying vec2 local_position;

void vertex() {
	local_position = VERTEX;
}

float hash(float n) {
	return fract(sin(n * 127.1 + 11.3) * 43758.5453);
}

void fragment() {
	vec2 texel = floor(local_position / pixel_size);
	vec2 cell = floor(texel / cell_size);
	ivec2 in_cell = ivec2(texel - cell * cell_size);
	vec3 colour = vec3(0.0);
	// the ripple: whether this cell is on one of its rings, and how strong it still is
	float ring = 0.0;
	if (ripple_time >= 0.0 && ripple_time < ripple_life) {
		float t = floor(ripple_time * frame_rate) / frame_rate;
		vec2 middle = (cell + 0.5) * cell_size * pixel_size;
		float d = length(middle - ripple_center);
		for (float k = 0.0; k < ripple_rings; k += 1.0) {
			float r = t * ripple_speed - k * ripple_spacing;
			if (r > 0.0 && abs(d - r) < cell_size.y * pixel_size * 0.5) {
				ring = (1.0 - t / ripple_life) * (1.0 - k / (ripple_rings + 1.0));
				break;
			}
		}
	}
	if (ring > 0.0 && mod(cell.y, row_spacing) >= 0.5) {
		int index = 126 - 32; // '~'
		ivec2 source = ivec2(index % 16, index / 16) * ivec2(cell_size) + in_cell;
		if (dot(texelFetch(glyphs, source, 0).rgb, vec3(0.2126, 0.7152, 0.0722)) > 0.5) {
			colour = wave_color.rgb * mix(brightness, 1.0, ring);
		}
	} else if (mod(cell.y, row_spacing) < 0.5) {
		float line = floor(cell.y / row_spacing);
		float depth = clamp(local_position.y / view_height, 0.0, 1.0);
		float time = floor(TIME * frame_rate) / frame_rate * speed;
		// one swell for every line: the phase steps line by line, so the crests make diagonal
		// bands rolling to the right; a little ripple per line keeps it from looking printed
		float k = mix(0.8, 0.5, depth);
		float velocity = mix(1.0, 2.0, depth);
		float h = 0.82 * sin(cell.x * k - time * velocity + line * line_phase)
				+ 0.18 * sin(cell.x * k * 2.7 + time * velocity * 0.6 + hash(line) * 6.283);
		h *= mix(0.75, 1.0, depth);
		if (ring > 0.0) {
			h = 1.0;
		}
		int code = 94; // '^'
		if (h < -0.55) {
			code = 95; // '_'
		} else if (h < -0.2) {
			code = 46; // '.'
		} else if (h < 0.2) {
			code = 45; // '-'
		} else if (h < 0.55) {
			code = 126; // '~'
		}
		int index = code - 32;
		ivec2 source = ivec2(index % 16, index / 16) * ivec2(cell_size) + in_cell;
		vec4 glyph = texelFetch(glyphs, source, 0);
		if (dot(glyph.rgb, vec3(0.2126, 0.7152, 0.0722)) > 0.5) {
			colour = wave_color.rgb * mix(brightness, 1.0, ring);
		}
	}
	float alpha = 1.0;
	if (transparent_background) {
		alpha = step(0.001, max(colour.r, max(colour.g, colour.b)));
	}
	COLOR = vec4(colour, alpha);
}
