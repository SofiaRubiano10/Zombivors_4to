shader_type canvas_item;
render_mode unshaded;

// Clase 9: así ve el mundo un zombi. Va encima de todo (cámara y HUD) y debajo de los
// menús. Son efectos simples y baratos, pensados para el renderizador Compatibility:
// - Color: los tonos se apagan y las sombras tiran a verde enfermo; lo brillante
//   (comida, ojos, letreros) se conserva.
// - Borde: se oscurece y se tiñe de rojo con cada latido del Pulso.
// - Aberración: los colores se separan hacia los bordes; más con poca vida y
//   con un enemigo encima.
// - Latido: la imagen se "hincha" un poco en cada golpe del corazón.
// - Grano y un parpadeo leve, como de mala vista.
// La maneja vista_zombi.gd; aquí solo se dibuja.

uniform sampler2D pantalla : hint_screen_texture, filter_linear;
uniform float tiempo = 0.0;
uniform float amenaza : hint_range(0.0, 1.0) = 0.0;
uniform float golpe : hint_range(0.0, 1.0) = 0.0;     // el latido ahora mismo
uniform float herida : hint_range(0.0, 1.0) = 0.0;    // 0 sano, 1 crítico (<40 % vida)
uniform float pudricion : hint_range(0.0, 1.0) = 0.0; // 0 vida llena, 1 sin vida (continuo)
uniform float dolor : hint_range(0.0, 1.0) = 0.0;     // destello al recibir un golpe
uniform float desaturar : hint_range(0.0, 1.0) = 0.25;
uniform vec3 tinte_sombra : source_color = vec3(0.16, 0.26, 0.18);
uniform vec3 tinte_luz : source_color = vec3(1.0, 0.96, 0.88);
uniform float grano : hint_range(0.0, 0.3) = 0.05;
uniform float vineta : hint_range(0.0, 2.0) = 0.9;
uniform float aspecto = 1.7778;

float azar(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 c = uv - 0.5;
	c.x *= aspecto;
	float r = length(c);
	// Latido: la imagen se acerca un poco desde el centro y vuelve.
	float hincha = golpe * amenaza * 0.012;
	uv = 0.5 + (uv - 0.5) * (1.0 - hincha);
	// Ondula apenas con poca vida, como una vista que no enfoca.
	uv.x += sin(uv.y * 40.0 + tiempo * 3.0) * 0.0007 * herida;
	// Aberración de color hacia los bordes (escala suave con la descomposición).
	float sep = (0.0012 + 0.0022 * pudricion + 0.004 * amenaza + 0.0035 * herida + 0.006 * dolor) * smoothstep(0.18, 0.92, r);
	vec2 dir = normalize(uv - 0.5 + 1e-5);
	vec3 col;
	col.r = texture(pantalla, uv + dir * sep).r;
	col.g = texture(pantalla, uv).g;
	col.b = texture(pantalla, uv - dir * sep).b;
	// Color de zombi: menos saturado y sombras verdosas a medida que se pudren los ojos.
	float luz = dot(col, vec3(0.299, 0.587, 0.114));
	vec3 gris = vec3(luz);
	col = mix(col, gris, clamp(desaturar + 0.22 * pudricion + 0.25 * herida, 0.0, 0.82));
	vec3 tono = mix(tinte_sombra, tinte_luz, smoothstep(0.0, 0.72, luz));
	col *= mix(vec3(1.0), tono * 1.15, 0.48 + 0.24 * pudricion);
	col = mix(col, col * vec3(1.25, 0.75, 0.75), 0.4 * dolor);
	// Borde oscuro que late rojo.
	float borde = smoothstep(0.45, 1.25, r * (vineta + 0.14 * pudricion));
	vec3 rojo = vec3(0.45, 0.02, 0.03);
	float latido_rojo = clamp(amenaza * (0.35 + 0.65 * golpe) + herida * 0.42, 0.0, 1.0);
	col = mix(col, col * 0.35, borde * (0.55 + 0.2 * pudricion));
	col = mix(col, rojo, borde * latido_rojo * 0.7);
	// Grano y parpadeo leve.
	float g = azar(floor(FRAGCOORD.xy * 0.5) + fract(tiempo * 7.0) * 100.0) - 0.5;
	col += g * grano * (0.55 + 0.45 * pudricion + 0.65 * herida);
	col *= 0.97 + 0.03 * sin(tiempo * 31.0) * sin(tiempo * 7.3);
	COLOR = vec4(col, 1.0);
}
