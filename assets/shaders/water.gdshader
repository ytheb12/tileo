shader_type spatial;
render_mode blend_mix, cull_back, specular_disabled;
// Stylised water: gentle waves, lighter at grazing angles.
// Specular is off so the sun never shows up as a bright reflection on the sea or ponds.

uniform vec4 deep : source_color = vec4(0.16, 0.55, 0.82, 1.0);
uniform vec4 shallow : source_color = vec4(0.45, 0.82, 0.95, 1.0);
uniform float alpha = 0.85;
uniform float wave_height = 0.02;
uniform float wave_scale = 1.6;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w = sin(world_pos.x * wave_scale + TIME * 1.3) * cos(world_pos.z * wave_scale * 0.8 + TIME * 1.1);
	VERTEX.y += w * wave_height;
}

void fragment() {
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 col = mix(deep.rgb, shallow.rgb, fres * 0.8 + 0.1);
	ALBEDO = col;
	ROUGHNESS = 1.0;
	ALPHA = alpha;
}
