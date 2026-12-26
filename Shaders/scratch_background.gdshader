shader_type canvas_item;

#include "res://Shaders/card_shape.gdshaderinc"

// Ticket boundary — stays fixed regardless of how the artwork is framed below.
// The shape itself comes from card_shape.gdshaderinc (set by the level).
uniform vec2 circle_center;  // card center in the sprite's own UV space, 0-1
uniform vec2 texture_size;   // size of the background texture in pixels
uniform float pixel_size = 4.0;  // the edge is cut in steps this big, like the foil's
uniform float edge_softness : hint_range(0.0, 50.0) = 2.0;

// Artwork framing — how the image sits inside that fixed boundary.
uniform vec2 image_offset = vec2(0.0, 0.0);  // pan, in UV units
uniform float image_zoom : hint_range(0.05, 10.0) = 1.0;  // >1 zooms in
uniform float image_rotation = 0.0;  // radians

void fragment() {
	vec2 local_px = (UV - circle_center) * texture_size;
	float alpha = 1.0 - smoothstep(-edge_softness, edge_softness, card_sdf((floor(local_px / pixel_size) + 0.5) * pixel_size));

	vec2 uv = UV - 0.5;
	uv /= image_zoom;
	float s = sin(image_rotation);
	float c = cos(image_rotation);
	uv = mat2(vec2(c, s), vec2(-s, c)) * uv;
	uv += 0.5 + image_offset;

	COLOR = texture(TEXTURE, uv);
	COLOR.a *= alpha;
}
