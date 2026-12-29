shader_type canvas_item;
render_mode unshaded;

uniform bool mobile_fast = false;

varying vec4 ink;

void vertex() {
	ink = COLOR;
}

void fragment() {
	if (mobile_fast) {
		float a = texture(TEXTURE, UV).a * 0.85;
		COLOR = vec4(ink.rgb, ink.a * a);
	} else {
		vec2 dx = dFdx(UV) * 1.15;
		vec2 dy = dFdy(UV) * 1.15;
		float a = texture(TEXTURE, UV).a * 0.34;
		a += (texture(TEXTURE, UV + dx).a + texture(TEXTURE, UV - dx).a) * 0.165;
		a += (texture(TEXTURE, UV + dy).a + texture(TEXTURE, UV - dy).a) * 0.165;
		COLOR = vec4(ink.rgb, ink.a * a);
	}
}
