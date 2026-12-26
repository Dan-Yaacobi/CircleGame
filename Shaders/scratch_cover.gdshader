shader_type canvas_item;

// Silver scratch-off foil.
//
// TEXTURE is the runtime scratch mask: r=1 means still covered, r=0 means
// revealed. It spans the square of side 2 * card_extent around the card's
// center. Sample it with linear filtering (ScratchCircle sets that) so the
// torn edges below come out smooth before they're snapped to foil pixels.

#include "res://Shaders/card_shape.gdshaderinc"

// The foil's mid tone; the highlights and shadows are derived from it.
uniform vec4 cover_color : source_color = vec4(0.55, 0.57, 0.62, 1.0);
uniform float card_extent = 350.0;  // ScratchCircle.curr_radius

group_uniforms Foil;
// What's stamped into the foil: 0 = diamond lines, then one per ability stat
// (set by AbilityScratch): 1 = clovers, 2 = growing rings, 3 = chevrons.
uniform int pattern : hint_range(0, 3) = 0;
uniform float pattern_spacing = 112.0;  // card px between stamped shapes
// Card px per foil "pixel", so the foil is as chunky as the card art.
uniform float pixel_size : hint_range(1.0, 16.0, 1.0) = 4.0;
// Brightness bands the foil is quantized to (fewer = more pixel-art).
uniform int color_steps : hint_range(2, 16) = 7;
uniform float brush_strength : hint_range(0.0, 0.5) = 0.10;  // brushed-metal streaks
uniform float emboss_spacing = 56.0;  // card px between the embossed diamond lines
uniform float emboss_strength : hint_range(0.0, 0.3) = 0.1;
group_uniforms;

group_uniforms Shine;
uniform float sheen_strength : hint_range(0.0, 1.0) = 0.38;  // the light band sweeping across
uniform float sheen_speed = 0.22;  // sweeps per second
uniform float sheen_width : hint_range(0.02, 0.5) = 0.14;
uniform float holo_strength : hint_range(0.0, 0.5) = 0.07;  // rainbow tint in the shine
uniform float glitter_density : hint_range(0.0, 0.1) = 0.012;  // fraction of foil pixels that twinkle
// Extra glint around the coin (card-local px), set by ScratchCircle.
uniform vec2 light_pos = vec2(0.0, 0.0);
uniform float light_radius = 150.0;
uniform float light_strength : hint_range(0.0, 1.0) = 0.22;
group_uniforms;

group_uniforms Scratches;
// How ragged the torn foil edges are (0 = follows the mask exactly).
uniform float tear_roughness : hint_range(0.0, 0.8) = 0.35;
uniform float shadow_alpha : hint_range(0.0, 1.0) = 0.28;  // foil's shadow on the card
group_uniforms;

const vec2 LIGHT_DIR = vec2(-0.7071, -0.7071);  // light from the top-left, like the card art

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

vec2 to_uv(vec2 card_px) {
	return card_px / (2.0 * card_extent) + 0.5;
}

// Ragged threshold offset for a foil pixel: torn foil, not a clean circle.
float tear(vec2 q) {
	return ((vnoise(q * 0.09) - 0.5) + (vnoise(q * 0.31) - 0.5) * 0.5) * tear_roughness;
}

float covered_at(sampler2D mask, vec2 q) {
	return step(0.5, texture(mask, to_uv(q)).r + tear(q));
}

float emboss_line(vec2 q) {
	vec2 r = vec2(q.x + q.y, q.x - q.y) / emboss_spacing;
	vec2 f = abs(fract(r) - 0.5);
	float w = pixel_size * 0.75 / emboss_spacing;
	return step(0.5 - w, max(f.x, f.y));
}

// Clovers: four leaves around the middle, and a stem.
float clover(vec2 c) {
	vec2 a = abs(c);
	float leaf = step(length(a - vec2(0.16)), 0.14);
	float stem = step(abs(c.x - c.y * 0.35), 0.03) * step(0.0, c.y) * step(c.y, 0.45);
	return max(leaf, stem);
}

// Rings growing out of a dot.
float rings(vec2 c) {
	float r = length(c);
	return max(step(r, 0.08), max(step(abs(r - 0.21), 0.035), step(abs(r - 0.37), 0.05)));
}

// A pair of arrowheads racing to the right.
float chevrons(vec2 c) {
	float x = c.x + abs(c.y);
	float bars = max(step(abs(x - 0.02), 0.065), step(abs(x - 0.27), 0.065));
	return bars * step(abs(c.y), 0.27);
}

// 1 where the foil is stamped, 0 elsewhere.
float stamped(vec2 q) {
	if (pattern == 0) {
		return emboss_line(q);
	}
	vec2 p = q / pattern_spacing;
	p.x += 0.5 * mod(floor(p.y), 2.0);  // every other row shifted half a step
	vec2 c = fract(p) - 0.5;
	return pattern == 1 ? clover(c) : (pattern == 2 ? rings(c) : chevrons(c));
}

void fragment() {
	vec2 local_px = (UV - 0.5) * 2.0 * card_extent;
	// Snap to the foil's pixel grid.
	vec2 q = (floor(local_px / pixel_size) + 0.5) * pixel_size;
	float px = pixel_size;
	float boundary_alpha = step(card_sdf(q), 0.0);

	float cov = covered_at(TEXTURE, q);
	if (cov < 0.5) {
		// Scratched off. Right next to foil that's toward the light, the
		// foil's raised edge casts a little shadow onto the card.
		float shadow = covered_at(TEXTURE, q + LIGHT_DIR * px * 1.5);
		COLOR = vec4(0.12, 0.09, 0.14, shadow_alpha * shadow * boundary_alpha);
	} else {
		// --- Foil surface brightness (0..1) ---
		vec2 n = local_px / card_extent;
		float v = 0.52;
		v += (vnoise(vec2(q.x * 0.015, q.y * 0.55)) - 0.5) * brush_strength * 2.0;  // brushed grain
		v += -dot(n, vec2(0.5)) * 0.10;  // lit from the top-left
		float diag = dot(n, normalize(vec2(1.0, 0.55)));
		float phase = fract(diag * 0.45 - TIME * sheen_speed);
		float band = smoothstep(sheen_width, 0.0, abs(phase - 0.5));
		float band2 = smoothstep(sheen_width * 0.35, 0.0, abs(fract(phase + 0.09) - 0.5));
		v += band * sheen_strength + band2 * sheen_strength * 0.6;
		float stamp = stamped(q);
		v += emboss_strength * (stamped(q - px * vec2(1.0, 1.0)) - stamp);  // highlight + groove
		if (pattern != 0) {
			v -= emboss_strength * stamp;  // solid shapes read as a darker print
		}
		v += light_strength * smoothstep(light_radius, 0.0, length(q - light_pos));

		// --- Edges: the card's rim and the torn edges of scratches ---
		float l = covered_at(TEXTURE, q + vec2(-px, 0.0));
		float r = covered_at(TEXTURE, q + vec2(px, 0.0));
		float u = covered_at(TEXTURE, q + vec2(0.0, -px));
		float d = covered_at(TEXTURE, q + vec2(0.0, px));
		vec2 to_hole = vec2(l - r, u - d);  // points from foil toward the scratched side
		bool torn = min(min(l, r), min(u, d)) < 0.5;
		float rim = 0.0;
		if (torn) {
			// Lifted foil edge: lit where it faces the light, dark where it doesn't.
			rim = dot(normalize(to_hole + vec2(0.0001)), -LIGHT_DIR) > 0.0 ? -0.35 : 0.45;
		}
		float edge_d = card_sdf(q);
		if (edge_d > -px * 3.0) {
			// Printed rim around the foil: a dark lip with a bright bevel inside it.
			vec2 e = vec2(px, 0.0);
			vec2 nrm = normalize(vec2(card_sdf(q + e.xy) - card_sdf(q - e.xy),
					card_sdf(q + e.yx) - card_sdf(q - e.yx)) + vec2(0.0001));
			float facing = dot(nrm, LIGHT_DIR);  // >0 on the top-left edge
			rim = edge_d > -px * 1.2 ? -0.4 : (facing > 0.0 ? 0.3 : -0.2);
		}
		v += rim;

		// Quantize like the rest of the pixel art.
		float steps = float(color_steps);
		v = clamp(floor(clamp(v, 0.0, 1.0) * steps + 0.5) / steps, 0.0, 1.0);

		vec3 dark = cover_color.rgb * 0.55;
		vec3 mid = cover_color.rgb * 1.08;
		vec3 light = mix(cover_color.rgb, vec3(1.0), 0.82);
		vec3 col = v < 0.5 ? mix(dark, mid, v * 2.0) : mix(mid, light, (v - 0.5) * 2.0);

		// Holographic tint riding on the shine.
		vec3 holo = 0.5 + 0.5 * cos(6.28318 * (diag * 0.6 + v * 0.4 + vec3(0.0, 0.33, 0.67)));
		col += (holo - 0.5) * holo_strength * (0.35 + band * 1.5);

		// Glitter: a few foil pixels twinkle on and off.
		vec2 cell = floor(local_px / px);
		float h = hash(cell);
		if (h < glitter_density && !torn) {
			float tw = pow(max(0.0, sin(TIME * (1.5 + h * 300.0) + h * 1000.0)), 12.0);
			col = mix(col, vec3(1.0), tw);
		}

		COLOR = vec4(col, boundary_alpha);
	}
}
