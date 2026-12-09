extends CharacterBody3D

# Taller 9 - Tarea A (Juan Diego): el humano que patrulla.
# Nivel 1: patrulla por un array de puntos recorrido con un índice.
# Nivel 2: ve con un rayo (RayCast3D "Vision") y persigue.
# Nivel 3: ataca de cerca, lo pierde con histéresis y lo busca donde lo vio.
# Avance T10: el ataque quita vida por la Salud (la invulnerabilidad limita la frecuencia).
# Clase 2: ve en un cono de 6 m y 90 grados hacia delante; los muros tapan la vista.
# Clase 2: si lo pierde (muro o distancia) no lo olvida: va a donde lo vio por
# última vez, mira alrededor y vuelve a su ruta.
# Clase 3: oye. Si el zombi hace ruido (hizo_ruido) y el radio del ruido lo alcanza,
# pasa a SOSPECHA: va a ese punto, mira alrededor y vuelve a su ruta.
# PATRULLA -> SOSPECHA -> PERSIGUE -> VUELVE.
# Clase 3: el contrato con el zombi (grupo "humanos"):
#  - puede_verme(pos): ¿vería al zombi si estuviera en pos? Lo usa el mordisco.
#  - aturdir(segundos): lo deja quieto y ciego (lo usa la embestida).
#  - sujetar(segundos): el zombi lo está mordiendo; no camina y se gira hacia él.
#    Si termina de girarse y lo ve, se suelta y ataca.
#  - devorado(): se lo comieron; avisa y desaparece.

signal sospecha
signal me_vio
signal aturdido_signal
signal devorado_signal

const COLOR_TRANQUILO = Color(0.698, 0.133, 0.133)
const COLOR_BUSCANDO = Color(0.92, 0.50, 0.16)
const COLOR_ALERTA = Color(0.98, 0.14, 0.14)
const COLOR_ATURDIDO = Color(1.0, 0.86, 0.16)
const COLOR_COMIBLE = Color(0.18, 0.96, 0.36)
const COLOR_FLASH = Color(1.0, 0.97, 0.78)

enum Estado { PATRULLAR, ESPERAR, PERSEGUIR, ATACAR, BUSCAR, MIRAR, VOLVER, SOSPECHA, ATURDIDO, SUJETADO }

@export var rapidez = 2.0
@export var espera = 1.0
@export var rango_vision = 6.0
# Apertura total del cono, en grados. La mitad a cada lado del frente.
@export var angulo_vision = 90.0
@export var rango_ataque = 1.2
@export var rango_perder = 10.0
# Lo que se queda mirando alrededor en el último lugar donde lo vio.
@export var tiempo_busqueda = 3.0
# Si no logra llegar al último lugar (un muro en medio), se rinde a este tiempo.
@export var tiempo_max_buscar = 8.0
# Grados por segundo que gira mientras mira alrededor.
@export var giro_mirar = 90.0
@export var danio = 15
# Grados por segundo que se gira hacia el zombi mientras lo muerden.
# De espaldas le faltan 135° para verlo: a 75°/s tarda 1.8 s, más que el mordisco
# (1.2 s). Balance medido: con 90°/s solo funcionaba hasta 25° de la espalda
# exacta; con 75°/s funciona hasta unos 45° (la espalda "ancha").
@export var giro_forcejeo = 75.0
# Desplazamientos desde donde se colocó el NPC, no posiciones absolutas.
@export var ruta: Array[Vector3] = [Vector3.ZERO, Vector3(0, 0, -6)]

var estado = Estado.PATRULLAR
var puntos: Array[Vector3] = []
var indice = 0
var reloj = 0.0
var jugador = null
var ultimo_visto = Vector3.ZERO
# Dónde sonó el último ruido que oyó.
var punto_ruido = Vector3.ZERO
# Lo que le queda sujetado por el mordisco.
var sujetado = 0.0
# Feedback visual de estado (A1) y destello al recibir embestida (A2).
var borde_estado: ShaderMaterial = null
var aro_estado: MeshInstance3D = null
var mat_aro_estado: StandardMaterial3D = null
var flash_golpe = 0.0
var tiempo_amarillo_aturdido = 0.0
var pulso_estado = 0.0
var mordisco_jugador = null
# El modelo (personaje/modelo_guardia.tscn) trae el AnimationPlayer; sin modelo, no se anima.
@onready var anim = get_node_or_null("Modelo/AnimationPlayer")
@onready var vision = $Vision

func _ready():
	add_to_group("humanos")
	# Clase 8, mutación "Sombra": todos los humanos (también tirador y cazador) ven
	# y siguen al zombi a un 25 % menos de distancia.
	if Mutaciones.tiene("Sombra"):
		rango_vision *= 0.75
		rango_perder *= 0.75
	# Feedback A1: material propio por humano (rojo: te vio, amarillo: aturdido, verde: comible).
	borde_estado = BordeRojo.poner_propio(self)
	crear_aro_estado()
	jugador = get_tree().get_first_node_in_group("jugador")
	if jugador != null:
		mordisco_jugador = jugador.get_node_or_null("Mordisco")
	for d in ruta:
		puntos.append(global_position + d)
	if jugador != null and jugador.has_signal("hizo_ruido"):
		jugador.hizo_ruido.connect(_al_oir)

func _physics_process(delta):
	velocity += get_gravity() * delta
	reloj = maxf(reloj - delta, 0.0)
	sujetado = maxf(sujetado - delta, 0.0)
	# 1. MEDIR: solo cuenta como visto si está en rango y sin muro en medio.
	var d = distancia_a(jugador.global_position)
	var alerta = estado == Estado.PERSEGUIR or estado == Estado.ATACAR
	# Ya alerta, necesita más distancia para soltarlo: histéresis.
	var limite = rango_perder if alerta else rango_vision
	var ve = estado != Estado.ATURDIDO and d <= limite and lo_ve()
	if ve:
		ultimo_visto = jugador.global_position
	# 2. DECIDIR
	var nuevo = decidir(d, ve, alerta)
	if nuevo != estado:
		cambiar_a(nuevo, d)
	# 3. ACTUAR
	match estado:
		Estado.PATRULLAR:
			patrullar()
		Estado.ESPERAR:
			frenar()
		Estado.PERSEGUIR:
			perseguir(delta)
		Estado.ATACAR:
			atacar(delta)
		Estado.BUSCAR:
			ir_a(ultimo_visto)
		Estado.SOSPECHA:
			ir_a(punto_ruido)
		Estado.MIRAR:
			frenar()
			rotate_y(deg_to_rad(giro_mirar) * delta)
		Estado.VOLVER:
			ir_a(puntos[indice])
		Estado.ATURDIDO:
			frenar()
		Estado.SUJETADO:
			frenar()
			girar_hacia(jugador.global_position, giro_forcejeo * delta)
	move_and_slide()
	actualizar_estado_visual(delta)

# El orden ES la regla: el primer if que se cumple gana.
func decidir(d, ve, alerta):
	# Aturdido no decide nada hasta que se le pasa; luego mira alrededor.
	if estado == Estado.ATURDIDO:
		return Estado.MIRAR if reloj <= 0.001 else estado
	# Sujetado: si ya se giró lo suficiente para verlo, se suelta (abajo, ATACAR).
	if estado == Estado.SUJETADO and not ve:
		return Estado.MIRAR if sujetado <= 0.001 else estado
	if ve and d <= rango_ataque:
		return Estado.ATACAR
	if ve:
		return Estado.PERSEGUIR
	# Lo acaba de perder: va a donde lo vio por última vez.
	if alerta:
		return Estado.BUSCAR
	match estado:
		Estado.BUSCAR:
			if distancia_a(ultimo_visto) <= 0.3 or reloj <= 0.001:
				return Estado.MIRAR
		Estado.SOSPECHA:
			if distancia_a(punto_ruido) <= 0.3 or reloj <= 0.001:
				return Estado.MIRAR
		Estado.MIRAR:
			if reloj <= 0.001:
				return Estado.VOLVER
		Estado.VOLVER:
			if distancia_a(puntos[indice]) <= 0.3:
				return Estado.PATRULLAR
		Estado.PATRULLAR:
			if reloj > 0.001:
				return Estado.ESPERAR
		Estado.ESPERAR:
			if reloj <= 0.001:
				return Estado.PATRULLAR
	return estado

# Los relojes se ponen al ENTRAR al estado, no mientras dura.
func cambiar_a(nuevo, d):
	var antes = estado
	estado = nuevo
	if alerta_en(nuevo) and not alerta_en(antes):
		Sonidos.tocar("alerta")
		me_vio.emit()
	if estado == Estado.BUSCAR or estado == Estado.SOSPECHA:
		reloj = tiempo_max_buscar
	elif estado == Estado.MIRAR:
		reloj = tiempo_busqueda
	print(name, " -> ", Estado.keys()[estado], " cuadro ",
		Engine.get_physics_frames(), " a ", snappedf(d, 0.01), " m")

# El ruido llega hasta "radio" metros desde donde sonó: si estoy dentro, lo oigo.
# Persiguiendo no se distrae: ya sabe dónde está el zombi.
func _al_oir(posicion, radio):
	if estado == Estado.PERSEGUIR or estado == Estado.ATACAR:
		return
	if distancia_a(posicion) > radio:
		return
	punto_ruido = posicion
	if estado != Estado.SOSPECHA:
		cambiar_a(Estado.SOSPECHA, distancia_a(posicion))
		sospecha.emit()
	else:
		# Otro ruido mientras ya sospechaba: cambia de destino y renueva la paciencia.
		reloj = tiempo_max_buscar

# Lo que hace al verlo, aparte para que otros tipos de humano (el tirador) lo cambien.
func perseguir(_delta):
	ir_a(jugador.global_position)

func atacar(_delta):
	frenar()
	reproducir("attack-melee-right")
	golpear()

# Mientras siga pegado, golpea: la invulnerabilidad de la Salud decide cada cuánto cuenta.
func golpear():
	var salud = jugador.get_node_or_null("Salud")
	if salud != null:
		salud.recibir_golpe(danio)

static func alerta_en(e):
	return e == Estado.PERSEGUIR or e == Estado.ATACAR

# --- Contrato ---------------------------------------------------------------

# ¿Vería al zombi si estuviera en pos? Misma regla que usa para decidir.
func puede_verme(pos):
	if estado == Estado.ATURDIDO:
		return false
	var limite = rango_perder if alerta_en(estado) else rango_vision
	return distancia_a(pos) <= limite and ve_punto(pos)

func aturdir(segundos):
	reloj = segundos
	flash_golpe = 1.0
	# Breve instante amarillo al impactar para que se lea embestir -> aturdido -> verde (comer).
	tiempo_amarillo_aturdido = 0.35
	reproducir("hit")
	if estado != Estado.ATURDIDO:
		cambiar_a(Estado.ATURDIDO, distancia_a(jugador.global_position))
	aturdido_signal.emit()
	frenar()

func crear_aro_estado():
	var aro = TorusMesh.new()
	aro.inner_radius = 0.46
	aro.outer_radius = 0.62
	aro.rings = 32
	aro.ring_segments = 6
	mat_aro_estado = StandardMaterial3D.new()
	mat_aro_estado.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_aro_estado.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_aro_estado.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat_aro_estado.albedo_color = Color(COLOR_TRANQUILO, 0.0)
	aro_estado = MeshInstance3D.new()
	aro_estado.name = "AroEstado"
	aro_estado.mesh = aro
	aro_estado.scale = Vector3(1.0, 0.12, 1.0)
	aro_estado.position = Vector3(0.0, 0.06, 0.0)
	aro_estado.material_override = mat_aro_estado
	aro_estado.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	aro_estado.visible = false
	add_child(aro_estado)

func es_comible() -> bool:
	if jugador == null or not is_instance_valid(jugador):
		return false
	if estado == Estado.SUJETADO:
		return true
	var alcance_m = mordisco_jugador.alcance if mordisco_jugador != null and "alcance" in mordisco_jugador else 1.2
	return distancia_a(jugador.global_position) <= alcance_m and not puede_verme(jugador.global_position)

func estado_visual() -> String:
	if estado == Estado.SUJETADO:
		return "comible"
	if estado == Estado.ATURDIDO:
		if tiempo_amarillo_aturdido <= 0.0 and es_comible():
			return "comible"
		return "aturdido"
	if es_comible():
		return "comible"
	if alerta_en(estado):
		return "alerta"
	if estado == Estado.SOSPECHA or estado == Estado.BUSCAR or estado == Estado.MIRAR:
		return "buscando"
	return "tranquilo"

func actualizar_estado_visual(delta):
	pulso_estado += delta
	tiempo_amarillo_aturdido = maxf(tiempo_amarillo_aturdido - delta, 0.0)
	flash_golpe = ControlEfectos.decaer(flash_golpe, 0.0, ControlEfectos.k_para(0.28), delta)
	var tipo = estado_visual()
	var color = COLOR_TRANQUILO
	var intensidad = 1.0
	var alcance = 4.2
	var relleno = 0.2
	var alfa_aro = 0.0
	var escala_aro = 1.0
	var onda = 0.5 + 0.5 * sin(pulso_estado * 7.5)
	match tipo:
		"comible":
			color = COLOR_COMIBLE
			intensidad = 2.9 + 0.7 * onda
			alcance = 12.0
			relleno = 0.52
			alfa_aro = 0.68 + 0.24 * onda
			escala_aro = 1.04 + 0.08 * onda
		"aturdido":
			color = COLOR_ATURDIDO
			intensidad = 2.9 + 0.6 * onda
			alcance = 13.0
			relleno = 0.55
			alfa_aro = 0.62 + 0.24 * onda
			escala_aro = 1.0 + 0.07 * onda
		"alerta":
			color = COLOR_ALERTA
			intensidad = 3.0 + 0.5 * onda
			alcance = 11.0
			relleno = 0.45
			alfa_aro = 0.55 + 0.2 * onda
		"buscando":
			color = COLOR_BUSCANDO
			intensidad = 1.75
			alcance = 7.0
			relleno = 0.28
			alfa_aro = 0.32
	if flash_golpe > 0.01:
		color = color.lerp(COLOR_FLASH, flash_golpe)
		intensidad = lerpf(intensidad, 6.2, flash_golpe)
		relleno = lerpf(relleno, 1.0, flash_golpe)
		alcance = maxf(alcance, 16.0)
		alfa_aro = maxf(alfa_aro, 0.9 * flash_golpe)
		escala_aro = maxf(escala_aro, 1.0 + 0.35 * flash_golpe)
	if borde_estado != null:
		borde_estado.set_shader_parameter("color", color)
		borde_estado.set_shader_parameter("intensidad", intensidad)
		borde_estado.set_shader_parameter("alcance", alcance)
		borde_estado.set_shader_parameter("relleno", relleno)
	if aro_estado != null and mat_aro_estado != null:
		aro_estado.visible = alfa_aro > 0.02
		if aro_estado.visible:
			mat_aro_estado.albedo_color = Color(color.r, color.g, color.b, alfa_aro)
			aro_estado.scale = Vector3(escala_aro, 0.12, escala_aro)

# El mordisco lo llama cada cuadro con un margen corto: si el zombi suelta,
# al rato el humano queda libre.
func sujetar(segundos):
	# Aturdido y mordido: no se recupera mientras lo muerden. Balance medido: sin
	# esto, tras la embestida había menos de 0.3 s para empezar a morder.
	if estado == Estado.ATURDIDO:
		reloj = maxf(reloj, segundos)
		return
	sujetado = maxf(sujetado, segundos)
	if estado != Estado.SUJETADO and not alerta_en(estado):
		cambiar_a(Estado.SUJETADO, distancia_a(jugador.global_position))

func devorado():
	print(name, " devorado")
	devorado_signal.emit()
	queue_free()

# ---------------------------------------------------------------------------

func lo_ve():
	return ve_punto(jugador.global_position)

# Alerta, ya no necesita el cono: le basta con no tener un muro en medio.
func ve_punto(pos):
	if not alerta_en(estado) and not en_cono_de(pos):
		return false
	# Se apunta al pecho: el origen del jugador está en los pies.
	var pecho = pos + Vector3(0, 0.9, 0)
	vision.target_position = vision.to_local(pecho)
	vision.force_raycast_update()
	if vision.is_colliding():
		# ¿Lo primero que tocó fue el jugador, o una pared?
		return vision.get_collider() == jugador
	return true

func patrullar():
	var destino = puntos[indice]
	if distancia_a(destino) < 0.1:
		indice = (indice + 1) % puntos.size()
		reloj = espera
		frenar()
		return
	ir_a(destino)

func ir_a(destino):
	# Rodea muros y muebles con la malla de navegación (navegacion.gd).
	var paso = Navegacion.siguiente_paso(get_world_3d(), global_position, destino)
	var hacia = paso - global_position
	hacia.y = 0.0
	# Ya está encima: Basis.looking_at no acepta un vector cero.
	if hacia.length() < 0.05:
		frenar()
		return
	var dir = hacia.normalized()
	velocity.x = dir.x * rapidez
	velocity.z = dir.z * rapidez
	basis = Basis.looking_at(dir)
	reproducir("walk")

func frenar():
	velocity.x = 0.0
	velocity.z = 0.0
	reproducir("idle")

# Los golpes y disparos se dejan terminar: frenar() se llama cada cuadro y si no,
# "idle" los cortaría en el primer cuadro. Entre animaciones hay una mezcla corta.
const DE_UNA_VEZ = ["attack-melee-right", "interact-right", "hit"]

func reproducir(animacion):
	if anim == null or not anim.has_animation(animacion):
		return
	if anim.current_animation in DE_UNA_VEZ and anim.is_playing() and not animacion in DE_UNA_VEZ:
		return
	anim.play(animacion, 0.15)

# Distancia en el suelo: si el otro salta, no "se aleja".
func distancia_a(p):
	var o = global_position
	return Vector2(p.x - o.x, p.z - o.z).length()

# El frente del humano es -Z (Basis.looking_at mira hacia -Z).
func en_cono_de(pos):
	var hacia = pos - global_position
	hacia.y = 0.0
	if hacia.length() < 0.01:
		return true
	var frente = -global_transform.basis.z
	frente.y = 0.0
	return rad_to_deg(frente.angle_to(hacia)) <= angulo_vision / 2.0

# Gira sobre sí mismo hacia un punto, sin pasar de "maximo" grados en este cuadro.
func girar_hacia(pos, maximo):
	var hacia = pos - global_position
	hacia.y = 0.0
	if hacia.length() < 0.01:
		return
	var frente = -global_transform.basis.z
	frente.y = 0.0
	var angulo = rad_to_deg(frente.signed_angle_to(hacia, Vector3.UP))
	rotate_y(deg_to_rad(clampf(angulo, -maximo, maximo)))
