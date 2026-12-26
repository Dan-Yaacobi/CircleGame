shader_type canvas_item;

// Makes a menu icon shine: a glint sweeps across it, small stars twinkle on it,
// and it bobs. Everything moves in whole art px and has hard edges, so it still
// reads as pixel art.

uniform vec4 shine_color : source_color = vec4(1.0, 0.98, 0.85, 1.0);
uniform float period = 2.6;      // seconds from one glint to the next
uniform float sweep_time = 0.8;  // seconds a glint takes to cross
uniform float phase = 0.0;       // seconds; keeps icons side by side out of step
uniform float bob_pixels = 1.0;  // art px up and down
uniform float art_pixel = 2.0;   // size of an art px, in local px

const float FPS = 12.0;

void vertex() {
	VERTEX.y += round(sin((TIME + phase) * 2.4) * bob_pixels) * art_pixel;
}

// A four-pointed star that grows, then shrinks. 1 = on it.
float star(vec2 pixel, vec2 center, float time) {
	float t = fract(time) * 3.0;  // twinkles for a third of its cycle
	if (t >= 1.0) {
		return 0.0;
	}
	float arm = floor(sin(t * PI) * 4.0);
	vec2 d = abs(pixel - center);
	return (min(d.x, d.y) < 0.5 && max(d.x, d.y) <= arm) ? 1.0 : 0.0;
}

void fragment() {
	vec2 size = 1.0 / TEXTURE_PIXEL_SIZE;
	vec2 pixel = floor(UV * size);
	float time = floor((TIME + phase) * FPS) / FPS;

	// The glint: a wide stripe with a thin one trailing it.
	float slant = pixel.x + floor(pixel.y * 0.5);
	float reach = size.x + size.y * 0.5 + 24.0;
	float head = floor(mod(time, period) / sweep_time * reach);
	float behind = head - slant;
	float shine = 0.0;
	if (behind >= 0.0 && behind < 9.0) {
		shine = (behind >= 2.0 && behind < 7.0) ? 0.75 : 0.4;
	} else if (behind >= 13.0 && behind < 16.0) {
		shine = 0.4;
	}

	float stars = star(pixel, floor(size * vec2(0.24, 0.27)), time / 2.1)
			+ star(pixel, floor(size * vec2(0.78, 0.40)), time / 2.7 + 0.35)
			+ star(pixel, floor(size * vec2(0.66, 0.80)), time / 2.4 + 0.70);
	COLOR.rgb = mix(COLOR.rgb, shine_color.rgb, max(shine, min(stars, 1.0)));
}
