shader_type canvas_item;
render_mode blend_mix;

// Replicates Flash PlaceObject3Tag blendMode=4 (SCREEN):
// out = 1 - (1 - dst) * (1 - src), so pure black backgrounds become transparent.
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_nearest;

void fragment() {
	vec4 src = texture(TEXTURE, UV) * COLOR;
	if (src.a <= 0.001) {
		discard;
	}
	vec4 dst = texture(screen_texture, SCREEN_UV);
	vec3 screened = 1.0 - (1.0 - dst.rgb) * (1.0 - src.rgb);
	COLOR = vec4(screened, src.a);
}
