shader_type canvas_item;

// Bands sliding at a phase change (burst / burst_seed, see the include)
#include "res://Shaders/phase_glitch.gdshaderinc"

// Esta es la variable que nuestro Tween va a controlar (de 0.0 a 1.0)
uniform float grayscale_amount : hint_range(0.0, 1.0) = 0.0;
// Colour split at the glitch's peak, in texture pixels
uniform float glitch_split = 3.0;

void fragment() {
    vec4 tex_color;
    if (burst > 0.0) {
        vec2 texel = TEXTURE_PIXEL_SIZE;
        vec2 uv = UV;
        uv.x += glitch_shift(floor(UV.y / texel.y)) * texel.x;
        float split = floor(glitch_split * burst + 0.5) * texel.x;
        tex_color = texture(TEXTURE, uv);
        tex_color.r = texture(TEXTURE, uv + vec2(split, 0.0)).r;
        tex_color.b = texture(TEXTURE, uv - vec2(split, 0.0)).b;
    } else {
        tex_color = texture(TEXTURE, UV);
    }
    // Fórmula matemática para la luminiscencia (escala de grises)
    float gray = dot(tex_color.rgb, vec3(0.299, 0.587, 0.114));
    // Mezclamos el color original con el gris según el grayscale_amount
    COLOR.rgb = mix(tex_color.rgb, vec3(gray), grayscale_amount);
    COLOR.a = tex_color.a;
}
