shader_type canvas_item;
// Colours the GDR map by map mode. mask.r holds the Bezirk index (0 = no land);
// palette is a 16×1 texture with one colour per Bezirk index.
uniform sampler2D mask : filter_nearest;
uniform sampler2D palette : filter_nearest;
uniform float strength = 0.55;
uniform int hover_index = -1;

void fragment() {
	vec4 base = texture(TEXTURE, UV);
	int idx = int(round(texture(mask, UV).r * 255.0));
	if (idx > 0) {
		vec4 pc = texture(palette, vec2((float(idx) + 0.5) / 16.0, 0.5));
		float lum = dot(base.rgb, vec3(0.333));
		// keep border lines dark, tint the land
		vec3 tinted = mix(base.rgb, pc.rgb * (0.55 + 0.45 * lum), strength * step(0.45, lum));
		if (idx == hover_index) tinted = mix(tinted, vec3(1.0), 0.25);
		COLOR = vec4(tinted, base.a);
	} else {
		COLOR = base;
	}
}
