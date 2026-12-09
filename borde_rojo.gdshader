shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back;

// Clase 6 - Criterio visual 1 (María Sofía): borde brillante en lo peligroso.
// Feedback A1: cada humano tiene su propia copia del material para cambiar entre
// rojo (te vio), amarillo (aturdido) y verde (se puede comer), más flash al chocar.

uniform vec3 color : source_color = vec3(0.698, 0.133, 0.133);
uniform vec3 jugador = vec3(0.0);
uniform float alcance = 5.0;
uniform float intensidad = 2.5;
uniform float relleno : hint_range(0.0, 1.0) = 0.25;

varying vec3 mundo;

void vertex() {
	mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.8);
	float canto = mix(relleno, 1.0, fresnel);
	float cerca = 1.0 - smoothstep(alcance - 1.0, alcance, distance(mundo.xz, jugador.xz));
	ALBEDO = color * canto * intensidad * cerca;
}
