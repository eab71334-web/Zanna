shader_type canvas_item;
// Fly's-eye lens: faint hexagonal facets that grow stronger toward the edges.

float hex_edge(vec2 p) {
	vec2 r = vec2(1.0, 1.7320508);
	vec2 a = mod(p, r) - r * 0.5;
	vec2 b = mod(p - r * 0.5, r) - r * 0.5;
	vec2 g = dot(a, a) < dot(b, b) ? a : b;
	g = abs(g);
	return smoothstep(0.40, 0.50, max(g.x, dot(g, r * 0.5)));
}

uniform float danger = 0.0;

void fragment() {
	vec2 c = UV - 0.5;
	float d = length(c * vec2(1.15, 1.0));
	float edge = smoothstep(0.18, 0.62, d);
	float line = hex_edge(FRAGCOORD.xy / 26.0) * (edge * 0.13);
	float shade = smoothstep(0.48, 0.78, d) * 0.65;
	vec4 lens = vec4(0.04, 0.01, 0.02, clamp(line + shade, 0.0, 0.85));
	float warn = danger * smoothstep(0.25, 0.65, d) * (0.65 + 0.35 * sin(TIME * 14.0));
	COLOR = mix(lens, vec4(0.9, 0.05, 0.02, max(lens.a, 0.75)), warn);
}
