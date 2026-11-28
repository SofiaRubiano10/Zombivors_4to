shader_type spatial;

// Clase 6 - Criterio visual 3 (María Sofía): el material del zombi con efectos.
// Usa el color (o la textura) del modelo y le agrega dos números:
// - flash: destello blanco al recibir un golpe (emisión: se ve aunque esté oscuro).
// - desaturar: mezcla cada color con su gris (luminancia): con poca vida el zombi
//   pierde el color y se va pareciendo a un cadáver.
// El modelo nuevo (Blender) usa colores planos y ojos que brillan: "color" y
// "emision" traen esos valores; "usa_textura" queda para modelos con textura.

uniform sampler2D textura : source_color, filter_nearest;
uniform bool usa_textura = false;
uniform vec4 color : source_color = vec4(1.0);
uniform vec3 emision : source_color = vec3(0.0);
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform float desaturar : hint_range(0.0, 1.0) = 0.0;
uniform float rugosidad = 0.8;

void fragment() {
	vec3 base = color.rgb;
	if (usa_textura) {
		base *= texture(textura, UV).rgb;
	}
	float gris = dot(base, vec3(0.299, 0.587, 0.114));
	base = mix(base, vec3(gris) * 0.8, desaturar);
	ALBEDO = mix(base, vec3(1.0), flash);
	// Los ojos se apagan un poco al pudrirse.
	EMISSION = emision * (1.0 - 0.6 * desaturar) + vec3(1.0) * flash * 1.5;
	ROUGHNESS = rugosidad;
}
