shader_type canvas_item;
// a colored glow around the screen's edges, with a light tint in the middle. 0 intensity hides it.

uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint : source_color = vec4(0.85, 0.0, 0.0, 1.0);

void fragment() {
	float edge = smoothstep(0.3, 0.75, length(UV - 0.5) * 1.3);
	COLOR = vec4(tint.rgb, intensity * (0.15 + 0.75 * edge));
}
