shader_type canvas_item;
render_mode unshaded;

// Parameterized inverse projection matching app/depth_camera.gd exactly.
uniform vec2 viewport_size = vec2(1280.0, 800.0);
uniform vec2 origin = vec2(640.0, 400.0);
uniform vec2 focus = vec2(1110.0, 705.0);
uniform vec4 projection = vec4(1.24, 0.736, 0.00049, 0.0); // zoom, slope, perspective, unused
uniform vec2 arena_size = vec2(2220.0, 1410.0);
uniform vec2 tex_size = vec2(1360.0, 960.0);
uniform vec3 env_tint = vec3(0.88, 0.91, 0.91);
uniform vec3 light_world = vec3(1110.0, 705.0, 36.0);
uniform vec3 light_color = vec3(0.36, 1.00, 1.48);
uniform float light_energy = 0.0;
uniform vec2 mine_pos_0 = vec2(-9999.0, -9999.0);
uniform vec2 mine_pos_1 = vec2(-9999.0, -9999.0);
uniform float time_sec = 0.0;
uniform float water_shimmer = 0.0;
uniform float vignette_strength = 0.56;
uniform bool lit = true;

void fragment() {
	vec2 screen_pos = UV * viewport_size;
	vec2 q = (screen_pos - origin) / max(0.001, projection.x);
	float denom = projection.y + q.y * projection.z;
	vec4 out_col = vec4(0.051, 0.071, 0.086, 1.0);

	if (denom > 0.02) {
		float rel_y = q.y / denom;
		vec2 world = focus + vec2(q.x * (1.0 - rel_y * projection.z), rel_y);

		if (world.x >= 0.0 && world.y >= 0.0 && world.x <= arena_size.x && world.y <= arena_size.y) {
			// Centered-cover mapping preserves aspect ratio without stretching.
			// For 1360x960 on 2220x1410, trims ~48 source pixels top and bottom.
			vec2 uv = world / max(vec2(1.0), arena_size);
			float arena_aspect = arena_size.x / max(1.0, arena_size.y);
			float tex_aspect = tex_size.x / max(1.0, tex_size.y);
			vec2 sample_uv = uv;
			if (arena_aspect > tex_aspect) {
				float scale_y = tex_aspect / arena_aspect;
				sample_uv.y = (uv.y - 0.5) * scale_y + 0.5;
			} else {
				float scale_x = arena_aspect / tex_aspect;
				sample_uv.x = (uv.x - 0.5) * scale_x + 0.5;
			}
			sample_uv = clamp(sample_uv, vec2(0.001), vec2(0.999));

			vec3 base = texture(TEXTURE, sample_uv).rgb;
			vec3 c = base * env_tint;

			if (lit) {
				// Cool sky fill, warm key light from upper-left, per-map depth vignette.
				float sky = 1.0 - smoothstep(0.02, 0.64, UV.y);
				vec2 key_d = UV - vec2(0.33, 0.30);
				float key = exp(-2.4 * dot(key_d, key_d));
				vec2 vig_d = UV - vec2(0.5, 0.5);
				float vignette = 1.0 - vignette_strength * dot(vig_d, vig_d);
				c = base * env_tint * mix(vec3(0.54, 0.71, 0.86), vec3(1.08, 1.15, 1.04), key) * vignette;
				c += sky * vec3(0.042, 0.084, 0.094);

				// Subtle dynamic river-surface shimmer for Huanglong River (off on detail=0).
				if (water_shimmer > 0.01) {
					float w1 = sin(world.x * 0.032 + time_sec * 1.65 + sin(world.y * 0.024) * 2.2);
					float w2 = sin(world.x * 0.051 - world.y * 0.019 + time_sec * 2.25);
					float caustic = smoothstep(0.35, 0.98, w1 * 0.55 + w2 * 0.45);
					float river_band = smoothstep(0.18, 0.88, uv.y);
					c += vec3(0.08, 0.14, 0.15) * caustic * water_shimmer * river_band;
				}

				// Warm golden aura under live primeval stone mines.
				vec2 v0 = (world - mine_pos_0) / vec2(68.0, 52.0);
				vec2 v1 = (world - mine_pos_1) / vec2(68.0, 52.0);
				c += vec3(0.20, 0.095, 0.015) * (exp(-dot(v0, v0)) + exp(-dot(v1, v1)));

				// Dynamic spell / moon-blade / essence pool light.
				if (light_energy > 0.005) {
					float altitude = max(0.0, light_world.z);
					vec2 d = (world - light_world.xy) / (94.0 + 0.68 * altitude);
					float fall = light_energy * (0.67 * exp(-dot(d, d)) + 0.33 * exp(-dot(d, d) * 3.4));
					float h_atten = clamp(1.0 - altitude / 240.0, 0.25, 1.0);
					c += (base * light_color + light_color * vec3(0.072, 0.173, 0.226)) * fall * h_atten;
				}
			}

			// Crisp subtle ground border highlight inside arena perimeter.
			float edge_x = min(world.x, arena_size.x - world.x);
			float edge_y = min(world.y, arena_size.y - world.y);
			float edge = min(edge_x, edge_y);
			if (edge < 3.0) {
				float b = 1.0 - smoothstep(0.8, 3.0, edge);
				c = mix(c, vec3(0.47, 0.52, 0.46), b * 0.72);
			}

			out_col = vec4(c, 1.0);
		}
	}

	COLOR = out_col;
}
