shader_type canvas_item;
// Highlights the hovered country on the Europe overview map. mask.r holds the country index
// (art/map/europe_countries_mask.png, see map_layout.json "country_index"; 0 = not clickable).
uniform sampler2D mask : filter_nearest;
uniform int hover_index = -1;

void fragment() {
	vec4 base = texture(TEXTURE, UV);
	int idx = int(round(texture(mask, UV).r * 255.0));
	if (idx > 0 && idx == hover_index) {
		COLOR = vec4(mix(base.rgb, vec3(1.0), 0.3), base.a);
	} else {
		COLOR = base;
	}
}
