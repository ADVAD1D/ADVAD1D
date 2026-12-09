shader_type canvas_item;

// The cinematics' "feed" style (driven by Scripts/Cinematics/ascii_feed.gd): a two-colour
// picture, black + the logo's celeste, drawn on a grid of glyph cells (kit in tools/ascii_feed/).
// Pixels brighter than lit_threshold are the ink, drawn in ink_color (the colour of the arena
// the scene leads to: the celeste by default); every other pixel is drawn black, so only the
// two colours ever show (the guide colours of the template are dark on purpose). On top of
// that this adds:
// - a soft neon halo around the ink, only here, never in the picture;
// - the window opening: at open_amount 0 nothing; between 0 and 1 only an outline that grows in
//   open_steps steps from the middle of frame_rect to its edges, over whatever is behind (the
//   picture is see-through until it's open, then the window is opaque black);
// - with opaque_margin off, the margin outside frame_rect stays see-through (but for the halo),
//   for a window that pops up over another;
// - the print: the content cells (content_rect) appear in reading order up to reveal_head,
//   with a block on the next one; everything outside content_rect (the window's frame and title
//   bar) shows as soon as the window is open;
// - a blinking cursor (cursor_cell, cursor_on);
// - a glitch: one row of cells slid sideways (glitch_row, glitch_shift in cells);
// - a ripple: rings of content cells in dithered inverse video spreading from a touch
//   (ripple_*);
// - with alpha_mask on, a shape over the window (the ending's hand): pixels with no alpha are
//   see-through but for the halo, the rest opaque black.

uniform vec2 cell_size = vec2(4.0, 6.0);
// Content cells (column, row, width, height). Zero width: the whole picture is content.
uniform vec4 content_rect = vec4(0.0);
// The window's frame in picture pixels (x, y, width, height), for the opening outline.
uniform vec4 frame_rect = vec4(0.0);
uniform float open_amount = 1.0;
uniform float open_steps = 5.0;
// Off: the pixels outside frame_rect show what's behind (a window over another window).
uniform bool opaque_margin = true;
// Content cells printed so far, counted row by row from the top left of content_rect. The
// default shows everything (the editor's view); the script sets it to 0 and moves it on.
uniform float reveal_head = 1000000.0;
// Off: the print has no block at its head (for content that is mostly empty, where it would
// look like a stray cursor).
uniform bool print_head = true;
uniform vec2 cursor_cell = vec2(-1.0, -1.0);
uniform bool cursor_on = false;
uniform float glitch_row = -1.0;
uniform float glitch_shift = 0.0;
// Rings of content cells shown in a dithered inverse video (every other pixel of the glyph
// flipped): the first ripple_radius picture pixels from ripple_center (a cell's middle within
// half ripple_width of it), the next ones ripple_spacing behind it; ripple_radius below 0 =
// none.
uniform vec2 ripple_center = vec2(0.0);
uniform float ripple_radius = -1.0;
uniform float ripple_width = 5.0;
uniform float ripple_rings = 2.0;
uniform float ripple_spacing = 18.0;
uniform bool alpha_mask = false;
uniform float lit_threshold = 0.5;
uniform vec4 ink_color : source_color = vec4(0.169, 1.0, 1.0, 1.0);
uniform vec4 glow_color : source_color = vec4(0.169, 1.0, 1.0, 1.0);
uniform float glow_strength = 0.4;
// Halo size in picture pixels (each one is 2 game pixels in the cinematics).
uniform float glow_radius = 1.4;

varying vec4 v_modulate;

void vertex() {
	// modulate and self_modulate, so fading the sprite still works
	v_modulate = COLOR;
}

void fragment() {
	// (all inline: passing TEXTURE to a function trips Godot's shader compiler)
	ivec2 size = textureSize(TEXTURE, 0);
	vec4 content = content_rect;
	if (content.z <= 0.0) {
		content = vec4(0.0, 0.0, floor(float(size.x) / cell_size.x), 100000.0);
	}
	float head = floor(reveal_head);
	bool opening = open_amount < 1.0 && frame_rect.z > 0.0;
	ivec2 outline_min = ivec2(0);
	ivec2 outline_max = ivec2(-1);
	if (opening) {
		float stage = min(floor(open_amount * open_steps) + 1.0, open_steps) / open_steps;
		vec2 half_size = max(floor(frame_rect.zw * stage * 0.5), vec2(1.0));
		vec2 centre = floor(frame_rect.xy + frame_rect.zw * 0.5);
		outline_min = ivec2(centre - half_size);
		outline_max = ivec2(centre + half_size - 1.0);
	}
	vec2 p = UV * vec2(size);
	ivec2 pixel = ivec2(floor(p));
	bool see_through = opening;
	if (alpha_mask) {
		see_through = see_through || texelFetch(TEXTURE, pixel, 0).a < 0.5;
	}
	if (!opaque_margin && frame_rect.z > 0.0) {
		see_through = see_through || float(pixel.x) < frame_rect.x || float(pixel.y) < frame_rect.y
				|| float(pixel.x) >= frame_rect.x + frame_rect.z
				|| float(pixel.y) >= frame_rect.y + frame_rect.w;
	}
	if (floor(p.y / cell_size.y) == glitch_row) {
		p.x -= glitch_shift * cell_size.x;
	}
	ivec2 t = ivec2(floor(p));
	float ink = 0.0;
	// The 5x5 picture pixels around this one: whether each shows ink (the picture, the opening
	// outline, the cursors) and, for the halo, a falloff by the distance to its square. The
	// middle one is this pixel.
	float halo = 0.0;
	for (int dy = -2; dy <= 2; dy++) {
		for (int dx = -2; dx <= 2; dx++) {
			ivec2 n = t + ivec2(dx, dy);
			if (n.x < 0 || n.y < 0 || n.x >= size.x || n.y >= size.y) {
				continue;
			}
			bool lit = false;
			if (opening) {
				bool inside = n.x >= outline_min.x && n.x <= outline_max.x
						&& n.y >= outline_min.y && n.y <= outline_max.y;
				// at 0 (before the opening starts) the window is closed: nothing at all
				lit = open_amount > 0.0 && inside && (n.x == outline_min.x || n.x == outline_max.x
						|| n.y == outline_min.y || n.y == outline_max.y);
			} else {
				vec2 cell = floor(vec2(n) / cell_size);
				vec2 in_cell = vec2(n) - cell * cell_size;
				// a glyph uses the cell's top-left 3x5; its last column and row are the gap
				bool glyph_area = in_cell.x < cell_size.x - 1.0 && in_cell.y < cell_size.y - 1.0;
				vec2 local = cell - content.xy;
				bool in_content = local.x >= 0.0 && local.y >= 0.0
						&& local.x < content.z && local.y < content.w;
				float index = local.y * content.z + local.x;
				bool printed = !in_content || index < head;
				if (in_content && index == head) {
					lit = glyph_area && print_head;
				} else if (printed) {
					if (cursor_on && glyph_area && all(equal(cell, cursor_cell))) {
						lit = true;
					} else {
						vec4 texel = texelFetch(TEXTURE, n, 0);
						lit = dot(texel.rgb, vec3(0.2126, 0.7152, 0.0722)) * texel.a > lit_threshold;
						if (in_content && ripple_radius >= 0.0) {
							float d = length((cell + 0.5) * cell_size - ripple_center);
							for (float k = 0.0; k < ripple_rings; k += 1.0) {
								float r = ripple_radius - k * ripple_spacing;
								if (r >= 0.0 && abs(d - r) < ripple_width * 0.5) {
									lit = glyph_area && (lit != ((n.x + n.y) % 2 == 0));
									break;
								}
							}
						}
					}
				}
			}
			if (lit) {
				if (dx == 0 && dy == 0) {
					ink = 1.0;
				}
				vec2 d = max(abs(p - (vec2(n) + 0.5)) - 0.5, vec2(0.0));
				halo += exp(-dot(d, d) / (glow_radius * glow_radius));
			}
		}
	}
	float glow = (1.0 - exp(-halo * 0.55)) * glow_strength;
	if (see_through) {
		// only the ink and its halo, blended over what's behind
		COLOR = vec4(ink > 0.0 ? ink_color.rgb : glow_color.rgb, max(ink, glow)) * v_modulate;
	} else {
		COLOR = vec4(mix(glow_color.rgb * glow, ink_color.rgb, ink), 1.0) * v_modulate;
	}
}
