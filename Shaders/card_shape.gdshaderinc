// The scratch card's outline, set from script by CardShape.apply_to_material().
// All positions are in the card's local px, card center at the origin.
//
// card_outline_count == 0 -> a circle of radius card_circle_radius (exact, cheap).
// card_outline_count >= 3 -> a closed polygon through the first that many
//                            points of card_outline (any simple polygon,
//                            convex or not).
// Keep the array size in step with CardShape.MAX_SHADER_POINTS.
uniform vec2 card_outline[64];
uniform int card_outline_count = 0;
uniform float card_circle_radius = 350.0;

// Signed distance to the card's edge in px: negative inside, positive outside.
float card_sdf(vec2 p) {
	if (card_outline_count < 3) {
		return length(p) - card_circle_radius;
	}
	// Polygon SDF (after Inigo Quilez): nearest edge distance, with the
	// sign flipped once per edge crossed by a ray from p.
	vec2 first = card_outline[0];
	float d = dot(p - first, p - first);
	float s = 1.0;
	for (int i = 0; i < card_outline_count; i++) {
		int j = (i == 0) ? card_outline_count - 1 : i - 1;
		vec2 vi = card_outline[i];
		vec2 vj = card_outline[j];
		vec2 e = vj - vi;
		vec2 w = p - vi;
		vec2 b = w - e * clamp(dot(w, e) / dot(e, e), 0.0, 1.0);
		d = min(d, dot(b, b));
		bool c1 = p.y >= vi.y;
		bool c2 = p.y < vj.y;
		bool c3 = e.x * w.y > e.y * w.x;
		if ((c1 && c2 && c3) || (!c1 && !c2 && !c3)) {
			s = -s;
		}
	}
	return s * sqrt(d);
}
