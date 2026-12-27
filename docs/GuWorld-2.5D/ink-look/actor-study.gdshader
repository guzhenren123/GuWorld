shader_type canvas_item;
render_mode unshaded;
uniform vec2 viewport_size;
uniform vec2 light_screen;
uniform vec3 light_color;
uniform vec3 haze_color;
uniform float energy;
uniform bool lit;
varying vec4 tint;
void vertex(){tint=COLOR;}
void fragment(){
	vec4 texel=texture(TEXTURE,UV);
	vec2 sx=dFdx(UV)*0.30;
	vec2 sy=dFdy(UV)*0.30;
	bool highres = textureSize(TEXTURE,0).x==2172;
	if(highres){
		texel=(texture(TEXTURE,UV-sx-sy)+texture(TEXTURE,UV-sy)+texture(TEXTURE,UV+sx-sy)
		      +texture(TEXTURE,UV-sx)+texel+texture(TEXTURE,UV+sx)
		      +texture(TEXTURE,UV-sx+sy)+texture(TEXTURE,UV+sy)+texture(TEXTURE,UV+sx+sy))/9.0;
	}
	vec3 c=texel.rgb;
	float edge=1.0-min(min(texture(TEXTURE,UV+dFdx(UV)*1.2).a,texture(TEXTURE,UV-dFdx(UV)*1.2).a),min(texture(TEXTURE,UV+dFdy(UV)*1.2).a,texture(TEXTURE,UV-dFdy(UV)*1.2).a));
	vec2 delta=light_screen-SCREEN_UV*viewport_size;
	float local=energy/(1.0+dot(delta,delta)/1900.0);
	c=mix(c,vec3(0.02,0.04,0.06),edge*0.64);
	c+=light_color*local*(1.0-edge)*0.18;
	COLOR=vec4(c,texel.a)*tint;
}