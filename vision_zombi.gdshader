shader_type canvas_item;
render_mode unshaded;

// Clase 8 + mejora de visión podrida: capa sobre el mundo 3D y DEBAJO del HUD (los
// textos y el minimapa se mantienen nítidos). Según "pudricion" (0 = vida llena,
// 1 = casi muerto), los ojos del zombi se enturbian progresivamente con desenfoque
// radial, película lechosa-verdosa de catarata, leve ondulación húmeda y manchas
// orgánicas flotantes en la periferia. Comer aclara de nuevo la vista.

uniform sampler2D pantalla : hint_screen_texture, filter_linear;
uniform vec2 centro = vec2(0.5, 0.5);        // Posición del zombi en UV de pantalla
uniform float aspecto = 1.7778;
uniform float radio = 0.62;                  // Radio más claro alrededor del zombi
uniform float borde = 0.28;                  // Suavidad de la transición a penumbra
uniform float oscuridad = 0.45;              // Opacidad de la zona oscura exterior
uniform float pudricion : hint_range(0.0, 1.0) = 0.0;
uniform float tiempo = 0.0;
uniform vec4 tinte : source_color = vec4(0.0, 0.0, 0.0, 1.0);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float ruido(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	v += 0.54 * ruido(p);
	v += 0.30 * ruido(p * 2.07 + vec2(4.1, -2.7));
	v += 0.16 * ruido(p * 4.19 + vec2(-3.3, 5.2));
	return v;
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 d = uv - centro;
	d.x *= aspecto;
	float dist = length(d);

	// Dos capas lentas de nubosidad orgánica (humor vítreo / catarata).
	vec2 p_nube = vec2(uv.x * aspecto, uv.y) * 2.8;
	float n1 = fbm(p_nube + vec2(tiempo * 0.045, -tiempo * 0.032));
	float n2 = fbm(p_nube * 1.9 - vec2(tiempo * 0.06, tiempo * 0.04) + n1 * 0.9);
	float catarata = smoothstep(0.32 - 0.14 * pudricion, 0.84, n1 * 0.6 + n2 * 0.4);

	// Zona donde pesa la turbidez: el centro inmediato del zombi siempre conserva lectura.
	float zona_media = smoothstep(radio * (0.28 - 0.14 * pudricion), radio + borde * 0.85, dist);
	float lejos = smoothstep(radio, radio + borde, dist);

	// Ondulación húmeda leve que empeora al pudrirse.
	float onda_f = (0.0005 + 0.0042 * pudricion * pudricion) * (0.25 + 0.75 * zona_media);
	vec2 uv_turbio = clamp(uv + vec2(n1 - 0.5, n2 - 0.5) * onda_f * 2.2, vec2(0.002), vec2(0.998));

	// Desenfoque radial suave de 8 muestras (mayor cuanto más baja la vida y más lejos del foco).
	float blur = (0.0011 + 0.0098 * pow(pudricion, 1.15)) * (0.16 * pudricion + 0.84 * zona_media);
	vec2 bx = vec2(blur / max(aspecto, 0.5), 0.0);
	vec2 by = vec2(0.0, blur);
	vec2 bd1 = (bx + by) * 0.7071;
	vec2 bd2 = (bx - by) * 0.7071;

	vec3 col = texture(pantalla, uv_turbio).rgb * 0.24;
	col += texture(pantalla, clamp(uv_turbio + bx, vec2(0.001), vec2(0.999))).rgb * 0.11;
	col += texture(pantalla, clamp(uv_turbio - bx, vec2(0.001), vec2(0.999))).rgb * 0.11;
	col += texture(pantalla, clamp(uv_turbio + by, vec2(0.001), vec2(0.999))).rgb * 0.11;
	col += texture(pantalla, clamp(uv_turbio - by, vec2(0.001), vec2(0.999))).rgb * 0.11;
	col += texture(pantalla, clamp(uv_turbio + bd1, vec2(0.001), vec2(0.999))).rgb * 0.08;
	col += texture(pantalla, clamp(uv_turbio - bd1, vec2(0.001), vec2(0.999))).rgb * 0.08;
	col += texture(pantalla, clamp(uv_turbio + bd2, vec2(0.001), vec2(0.999))).rgb * 0.08;
	col += texture(pantalla, clamp(uv_turbio - bd2, vec2(0.001), vec2(0.999))).rgb * 0.08;

	// Velo lechoso-verdoso de córnea opaca que se intensifica conforme baja la salud.
	vec3 velo_lechoso = mix(vec3(0.24, 0.29, 0.21), vec3(0.37, 0.40, 0.25), pudricion);
	float opacidad_velo = (0.05 + 0.34 * pudricion) * catarata * (0.28 + 0.72 * zona_media);
	col = mix(col, velo_lechoso, clamp(opacidad_velo, 0.0, 0.44));

	// Motas / filamentos oscuros de descomposición arrastrándose por los bordes.
	float filamento = smoothstep(0.60 - 0.12 * pudricion, 0.86, abs(n1 - n2) * 2.3 + n2 * 0.45);
	vec3 mugre = vec3(0.06, 0.085, 0.04);
	col = mix(col, mugre, filamento * pudricion * zona_media * 0.48);

	// Ligera pérdida de contraste cuando los ojos están muy turbios.
	float luma = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(col, vec3(luma) * vec3(0.94, 0.99, 0.87), pudricion * 0.26 * (0.3 + 0.7 * zona_media));

	// Oscuridad exterior y visión de túnel roja cuando acecha el cazador.
	float osc = clamp(lejos * oscuridad * (0.88 + 0.24 * n1), 0.0, 0.96);
	col = mix(col, tinte.rgb, osc);

	COLOR = vec4(col, 1.0);
}
