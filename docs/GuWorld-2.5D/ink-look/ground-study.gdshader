shader_type canvas_item;
render_mode unshaded;
uniform vec2 viewport_size;
uniform vec2 origin;
uniform vec2 focus;
uniform vec4 projection;
uniform vec2 arena_size;
uniform vec2 tex_size;
uniform vec3 env_tint;
uniform vec3 light_world;
uniform vec3 light_color;
uniform float light_energy;
uniform vec2 mine_pos_0;
uniform vec2 mine_pos_1;
uniform float time_sec;
uniform float water_shimmer;
uniform float vignette_strength;
uniform bool lit;
void fragment(){
	vec2 q=(SCREEN_UV * viewport_size-origin)/projection.x;
	float b=projection.y, k=projection.z;
	float yy=q.y/max(0.10,b+q.y*k);
	vec2 p=focus+vec2(q.x*(1.0-yy*k),yy);
	vec2 uv=p/arena_size;
	float scale=min(tex_size.x/arena_size.x,tex_size.y/arena_size.y);
	vec2 src=(uv-vec2(0.5))*arena_size*scale/tex_size+vec2(0.5);
	vec3 plate=texture(TEXTURE,clamp(src,vec2(0.001),vec2(0.999))).rgb;
	vec2 edge=min(p,arena_size-p);
	float m=min(edge.x,edge.y);
	float border=1.0-smoothstep(0.0,126.0,m);
	vec3 jade=vec3(0.35,0.419,0.396);
	vec3 c=mix(jade,plate,0.20+0.36*border);
	c += vec3(0.009,0.012,0.008)*(0.5-uv.y);
	if (lit) {
		vec2 d=(p-light_world.xy)/(36.0+0.32*light_world.z);
		c+=vec3(0.04,0.42,0.38)*exp(-dot(d,d))*light_energy;
	}
	c=mix(c,jade*0.92,1.0-smoothstep(0.0,64.0,m));
	COLOR=vec4(c,1.0);
}