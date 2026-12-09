shader_type canvas_item;
render_mode unshaded;

// The picture crashing (monitor_cinematic.tscn, the end of the simulation), on a full-screen
// ColorRect over everything but the CRT overlay, driven by monitor_cinematic.gd: it redraws the
// screen torn into bands slid sideways by whole cells, some bands in inverse video, blocks copied
// from somewhere else, the colours split; then the old monitor switching off: the picture
// squashed into a bright line and the line into a dot (collapse), and black (blackout).
// Everything is snapped to game pixels.

uniform sampler2D screen_texture : hint_screen_texture, filter_nearest;
// The scene's colour (the inverse video and the line's glow).
uniform vec4 ink_color : source_color = vec4(1.0, 0.169, 1.0, 1.0);
// The game's height in pixels (its width comes from the screen's aspect).
uniform float game_height = 300.0;
// How far bands slide: in cells of the feed (6 game pixels).
uniform float cell_width = 6.0;
// 0-1: how many bands tear and how far.
uniform float tear = 0.0;
// Colour split, in game pixels.
uniform float split = 0.0;
// 0-1: chance of a band in inverse video.
uniform float invert = 0.0;
// 0-1: chance of a block copied from somewhere else.
uniform float blocks = 0.0;
// Changes the pattern (a new value per stepped frame).
uniform float seed = 0.0;
// 0-0.6 squashes the picture into a line, 0.6-1 shrinks the line into a dot.
uniform float collapse = 0.0;
uniform float blackout = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233)) + seed * 17.137) * 43758.5453);
}

void fragment() {
	vec2 game_size = vec2(game_height * SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, game_height);
	vec2 pixel = floor(SCREEN_UV * game_size) + 0.5;
	// The switch-off: the picture squashed around the middle row, then the line shrinking
	float squash = clamp(collapse / 0.6, 0.0, 1.0);
	float shrink = clamp((collapse - 0.6) / 0.4, 0.0, 1.0);
	float half_height = mix(game_size.y * 0.5, 1.0, squash * squash * (3.0 - 2.0 * squash));
	float half_width = mix(game_size.x * 0.5, 1.0, shrink);
	vec2 centre = game_size * 0.5;
	vec2 from_centre = pixel - centre;
	bool outside = abs(from_centre.y) > half_height || abs(from_centre.x) > half_width;
	pixel.y = centre.y + from_centre.y * (game_size.y * 0.5) / half_height;
	// Bands: rows of 3 to 30 game pixels, a new layout each seed
	float band = floor(pixel.y / mix(3.0, 30.0, hash(vec2(floor(pixel.y / 30.0), 1.0))));
	float band_roll = hash(vec2(band, 2.0));
	if (band_roll < tear) {
		float cells = floor((hash(vec2(band, 3.0)) - 0.5) * 2.0 * tear * 14.0);
		pixel.x += cells * cell_width;
	}
	// Blocks of 4x2 cells copied from another place
	vec2 block = floor(pixel / vec2(cell_width * 4.0, 18.0));
	if (hash(block + 7.0) < blocks) {
		vec2 other = floor(vec2(hash(block + 11.0), hash(block + 13.0)) * game_size
				/ vec2(cell_width * 4.0, 18.0));
		pixel += (other - block) * vec2(cell_width * 4.0, 18.0);
	}
	vec2 uv = pixel / game_size;
	vec2 offset = vec2(split / game_size.x, 0.0);
	vec3 colour = vec3(texture(screen_texture, uv - offset).r, texture(screen_texture, uv).g,
			texture(screen_texture, uv + offset).b);
	if (hash(vec2(band, 5.0)) < invert) {
		float lit = max(colour.r, max(colour.g, colour.b));
		colour = ink_color.rgb * (1.0 - lit);
	}
	// The picture brightens as it gets thinner and ends as a hot line, then fades as a dot
	colour *= 1.0 + squash;
	colour = mix(colour, mix(ink_color.rgb, vec3(1.0), 0.6), squash * squash * squash * 0.85);
	colour *= 1.0 - shrink * shrink;
	if (outside) {
		colour = vec3(0.0);
	}
	COLOR = vec4(colour * (1.0 - blackout), 1.0);
}
