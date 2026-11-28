class_name Pulso
extends Node

# Clase 9: el palpito. Cuando CUALQUIER enemigo te persigue (no solo el cazador),
# se siente: late un corazón, la cámara late con él y la pantalla se tiñe de rojo
# en cada golpe. Cuanto más cerca está el que te persigue, más rápido (de 60 a 150
# latidos por minuto) y más fuerte. Si solo anda cerca sin haberte visto, se siente
# la mitad. Al perderte se calma en unos 2 s.
# Los valores son static: la cámara, el HUD y la vista del zombi los leen sin
# buscar este nodo (Pulso.amenaza, Pulso.golpe).

# 0 tranquilo, 1 encima.
static var amenaza = 0.0
# El golpe del latido ahora mismo (0 a 1): "lub" fuerte y "dub" más suave detrás.
static var golpe = 0.0
# Segundos desde el último latido.
static var desde_latido = 10.0

@export var distancia_calma = 10.0
@export var distancia_maxima = 2.0
@export var ppm_min = 60.0
@export var ppm_max = 150.0
# Separación entre el "lub" y el "dub", en segundos.
@export var separacion_dub = 0.17

var corazon: AudioStreamPlayer = null

func _ready():
	add_to_group("pulso")
	amenaza = 0.0
	golpe = 0.0
	desde_latido = 10.0
	corazon = AudioStreamPlayer.new()
	corazon.stream = Sonidos.latido()
	add_child(corazon)

func _process(delta):
	var jugador = get_tree().get_first_node_in_group("jugador")
	if jugador == null:
		return
	var objetivo = 0.0
	for h in get_tree().get_nodes_in_group("humanos"):
		objetivo = maxf(objetivo, amenaza_de(h, jugador.global_position))
	var k = 5.0 if objetivo > amenaza else 0.6
	amenaza = lerpf(amenaza, objetivo, 1.0 - exp(-k * delta))
	if amenaza < 0.02:
		amenaza = 0.0
	desde_latido += delta
	if amenaza > 0.05 and desde_latido >= 60.0 / lerpf(ppm_min, ppm_max, amenaza):
		desde_latido = 0.0
		corazon.volume_db = lerpf(-12.0, 2.0, amenaza)
		corazon.pitch_scale = lerpf(0.95, 1.1, amenaza)
		corazon.play()
	golpe = forma_latido(desde_latido, separacion_dub)

# Qué tanto aprieta un enemigo: el cazador trae su propia amenaza; los demás
# cuentan si te persiguen o atacan, y la mitad si solo están cerca.
func amenaza_de(h, pos):
	if "amenaza" in h:
		return h.amenaza
	if not "estado" in h or not h.has_method("alerta_en"):
		return 0.0
	var d = Vector2(h.global_position.x - pos.x, h.global_position.z - pos.z).length()
	var cerca = clampf(1.0 - (d - distancia_maxima) / (distancia_calma - distancia_maxima), 0.0, 1.0)
	if h.alerta_en(h.estado):
		return maxf(cerca, 0.3)
	return cerca * 0.35

# Dos golpes que se apagan rápido: el sonido de un corazón, en forma de curva.
static func forma_latido(t, dub):
	var lub = exp(-14.0 * t)
	var segundo = 0.0
	if t >= dub:
		segundo = 0.65 * exp(-14.0 * (t - dub))
	return clampf(lub + segundo, 0.0, 1.0)
