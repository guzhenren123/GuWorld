shader_type canvas_item;
render_mode unshaded;

uniform vec2 viewport_size = vec2(1280.0, 800.0);
uniform vec2 light_screen = vec2(640.0, 400.0);
uniform vec3 light_color = vec3(0.34, 0.94, 1.24);
uniform vec3 haze_color = vec3(0.30, 0.50, 0.56);
uniform float energy = 0.0;
uniform bool lit = true;
uniform bool mobile_fast = false;

varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec4 sample_color = texture(TEXTURE, UV);
	vec3 base = sample_color.rgb;
	if (lit && sample_color.a > 0.01) {
		float haze = 1.0 - smoothstep(0.02, 0.46, SCREEN_UV.y);
		if (mobile_fast) {
			vec3 c = mix(base * vec3(0.95, 0.97, 1.00), haze_color, haze * 0.18);
			if (energy > 0.0) {
				vec2 d = light_screen - SCREEN_UV * viewport_size;
				float fall = energy / (1.0 + max(1.0, dot(d, d)) / 16500.0);
				c += (base * (light_color * 0.45) + light_color * 0.07) * fall;
			}
			base = c;
		} else {
			vec2 dx = dFdx(UV);
			vec2 dy = dFdy(UV);
			// Warm sunlight rim from upper-left + directional spell rim light.
			// Never brighten fully transparent pixels outside the silhouette.
			float sunlight = 1.0 - texture(TEXTURE, UV - (dx + dy) * 1.6).a;

			vec3 c = base * vec3(0.92, 0.96, 1.00);
			c += vec3(0.31, 0.245, 0.115) * clamp(sunlight, 0.0, 1.0);
			c = mix(c, haze_color, haze * 0.22);
			if (energy > 0.0) {
				vec2 d = light_screen - SCREEN_UV * viewport_size;
				float d2 = max(1.0, dot(d, d));
				vec2 ray = d * inversesqrt(d2);
				float rim = 1.0 - texture(TEXTURE, UV + 2.2 * (ray.x * dx + ray.y * dy)).a;
				float fall = energy / (1.0 + d2 / 16500.0);
				c += (base * (light_color * 0.55) + light_color * 0.09) * fall;
				c += light_color * clamp(rim, 0.0, 1.0) * fall * 1.15;
			}
			base = c;
		}
	}
	COLOR = vec4(base, sample_color.a) * tint;
}
