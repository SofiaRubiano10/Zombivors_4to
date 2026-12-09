extends Node

# Autoload "Musica": banda sonora desoladora para el menú y la pausa, y capas muy
# tenues durante la partida que acompañan el ritmo en Re menor / Re frigio:
#   - Menú principal / pausa / fin de run / mutaciones -> musica_menu.wav
#   - Calma (exploración vacía)                        -> musica_calma.wav
#   - Tensión (sospecha, enemigo cerca, cierre pronto) -> musica_tension.wav
#   - Persecución (humano alerta o atacando)           -> musica_persecucion.wav
#   - Sorpresa (al ser descubierto o llegar el cazador)-> stinger_sorpresa.wav
#   - Salida de persecución (al lograr escapar)        -> stinger_alivio.wav
# Usa el bus Master, así obedece automáticamente el volumen de Config.

const RUTA_MENU = "res://sonidos/musica_menu.wav"
const RUTA_CALMA = "res://sonidos/musica_calma.wav"
const RUTA_TENSION = "res://sonidos/musica_tension.wav"
const RUTA_PERSECUCION = "res://sonidos/musica_persecucion.wav"
const RUTA_SORPRESA = "res://sonidos/stinger_sorpresa.wav"
const RUTA_ALIVIO = "res://sonidos/stinger_alivio.wav"

const GAIN_MENU = 0.19          # ≈ -14.4 dB (desoladora pero sin tapar SFX del menú)
const GAIN_PAUSA = 0.14         # ≈ -17.1 dB
const GAIN_MUTACIONES = 0.10    # ≈ -20.0 dB
const GAIN_CALMA = 0.068        # ≈ -23.3 dB (muy tenue bajo el ambiente de oficina)
const GAIN_TENSION_MIN = 0.068  # ≈ -23.3 dB
const GAIN_TENSION_MAX = 0.102  # ≈ -19.8 dB
const GAIN_PERS_BASE = 0.095    # ≈ -20.4 dB
const GAIN_PERS_EXTRA = 0.045   # hasta ≈ -17.1 dB con amenaza al máximo

const DB_SORPRESA = -16.2
const DB_SORPRESA_CAZADOR = -14.0
const DB_ALIVIO = -18.8
const COOLDOWN_SORPRESA = 5.5
const COOLDOWN_ALIVIO = 8.0
const RETARDO_ALIVIO = 1.25

var p_menu: AudioStreamPlayer
var p_calma: AudioStreamPlayer
var p_tension: AudioStreamPlayer
var p_persecucion: AudioStreamPlayer
var p_sorpresa: AudioStreamPlayer
var p_alivio: AudioStreamPlayer

var g_menu: float = 0.0
var g_calma: float = 0.0
var g_tension: float = 0.0
var g_persecucion: float = 0.0

var escena_actual: Node = null
var en_persecucion: bool = false
var estuvo_perseguido: bool = false
var tiempo_sin_persecucion: float = 0.0
var espera_sorpresa: float = 0.0
var espera_alivio: float = 0.0

func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	p_menu = _crear_reproductor(RUTA_MENU, true)
	p_calma = _crear_reproductor(RUTA_CALMA, true)
	p_tension = _crear_reproductor(RUTA_TENSION, true)
	p_persecucion = _crear_reproductor(RUTA_PERSECUCION, true)
	p_sorpresa = _crear_reproductor(RUTA_SORPRESA, false)
	p_alivio = _crear_reproductor(RUTA_ALIVIO, false)
	get_tree().node_added.connect(_al_agregar_nodo)

func _crear_reproductor(ruta: String, bucle: bool) -> AudioStreamPlayer:
	var p = AudioStreamPlayer.new()
	if ResourceLoader.exists(ruta):
		var s = load(ruta)
		if s is AudioStreamWAV and bucle and s.loop_mode == AudioStreamWAV.LOOP_DISABLED:
			s.loop_mode = AudioStreamWAV.LOOP_FORWARD
			s.loop_end = int(round(s.get_length() * s.mix_rate))
		p.stream = s
	p.volume_db = -80.0
	add_child(p)
	return p

func _al_agregar_nodo(nodo: Node):
	if nodo.has_signal("aparecio"):
		nodo.aparecio.connect(_al_aparecer_cazador)
	if nodo.has_signal("golpeado"):
		nodo.golpeado.connect(_al_recibir_golpe)

func _al_aparecer_cazador():
	disparar_sorpresa(DB_SORPRESA_CAZADOR, true)

func _al_recibir_golpe(_danio):
	if not en_persecucion:
		disparar_sorpresa(DB_SORPRESA - 1.2, false)

func disparar_sorpresa(db: float = DB_SORPRESA, forzar: bool = false):
	if p_sorpresa.stream == null or (espera_sorpresa > 0.0 and not forzar):
		return
	espera_sorpresa = COOLDOWN_SORPRESA
	p_sorpresa.volume_db = db
	p_sorpresa.pitch_scale = randf_range(0.97, 1.03)
	p_sorpresa.play()

func disparar_alivio():
	if p_alivio.stream == null or espera_alivio > 0.0:
		return
	espera_alivio = COOLDOWN_ALIVIO
	p_alivio.volume_db = DB_ALIVIO
	p_alivio.pitch_scale = randf_range(0.98, 1.02)
	p_alivio.play()

func _reiniciar_estado_escena():
	en_persecucion = false
	estuvo_perseguido = false
	tiempo_sin_persecucion = 0.0
	espera_sorpresa = 1.0
	var c = get_tree().get_first_node_in_group("cazador")
	if c != null and c.has_signal("aparecio") and not c.aparecio.is_connected(_al_aparecer_cazador):
		c.aparecio.connect(_al_aparecer_cazador)
	var pj = get_tree().get_first_node_in_group("jugador")
	var salud = pj.get_node_or_null("Salud") if pj != null else null
	if salud != null and salud.has_signal("golpeado") and not salud.golpeado.is_connected(_al_recibir_golpe):
		salud.golpeado.connect(_al_recibir_golpe)

func _process(delta):
	var actual = get_tree().current_scene
	if actual != escena_actual:
		escena_actual = actual
		_reiniciar_estado_escena()

	espera_sorpresa = maxf(espera_sorpresa - delta, 0.0)
	espera_alivio = maxf(espera_alivio - delta, 0.0)

	var obj_menu = 0.0
	var obj_calma = 0.0
	var obj_tension = 0.0
	var obj_pers = 0.0

	var partida = get_tree().get_first_node_in_group("partida")
	var en_menu_inicio = partida == null
	var fin = get_tree().get_first_node_in_group("fin_run")
	var mut = get_tree().get_first_node_in_group("pantalla_mutaciones")
	var en_fin = fin != null and fin.visible
	var en_mut = mut != null and mut.visible
	var en_pausa = get_tree().paused and not en_mut and not en_fin and partida != null and partida.estado == partida.Estado.JUGANDO

	if en_menu_inicio:
		obj_menu = GAIN_MENU
	elif en_pausa or en_fin:
		obj_menu = GAIN_PAUSA
	elif en_mut:
		obj_menu = GAIN_MUTACIONES
	else:
		var nivel = _nivel_alerta_global() # 2 persecución, 1 sospecha, 0 calma
		var amenaza = Pulso.amenaza
		var cierre_cerca = partida != null and (partida.tarde or partida.tiempo >= partida.tiempo_tarde - 30.0)
		var perseguido_ahora = nivel >= 2

		if perseguido_ahora and not en_persecucion:
			disparar_sorpresa(DB_SORPRESA, false)
			estuvo_perseguido = true
			tiempo_sin_persecucion = 0.0
		elif not perseguido_ahora and estuvo_perseguido:
			tiempo_sin_persecucion += delta
			if tiempo_sin_persecucion >= RETARDO_ALIVIO:
				estuvo_perseguido = false
				disparar_alivio()
		elif perseguido_ahora:
			tiempo_sin_persecucion = 0.0
		en_persecucion = perseguido_ahora

		var factor_alivio = 0.72 if p_alivio.playing else 1.0
		if perseguido_ahora:
			obj_calma = 0.012
			obj_tension = 0.036
			obj_pers = GAIN_PERS_BASE + GAIN_PERS_EXTRA * amenaza
		elif nivel == 1 or amenaza > 0.12 or cierre_cerca:
			var fuerza = clampf(maxf(amenaza, 0.45 if nivel == 1 else (0.55 if partida.tarde else 0.32)), 0.0, 1.0)
			obj_calma = 0.028 * factor_alivio
			obj_tension = lerpf(GAIN_TENSION_MIN, GAIN_TENSION_MAX, fuerza) * factor_alivio
			obj_pers = 0.0
		else:
			obj_calma = GAIN_CALMA * factor_alivio
			obj_tension = 0.0
			obj_pers = 0.0

	g_menu = _suavizar(g_menu, obj_menu, 1.4 if obj_menu > g_menu else 2.2, delta)
	g_calma = _suavizar(g_calma, obj_calma, 0.9 if obj_calma > g_calma else 1.6, delta)
	g_tension = _suavizar(g_tension, obj_tension, 1.3 if obj_tension > g_tension else 0.75, delta)
	g_persecucion = _suavizar(g_persecucion, obj_pers, 2.8 if obj_pers > g_persecucion else 0.65, delta)

	_aplicar(p_menu, g_menu)
	_aplicar(p_calma, g_calma)
	_aplicar(p_tension, g_tension)
	_aplicar(p_persecucion, g_persecucion)

func _nivel_alerta_global() -> int:
	var maximo = 0
	for h in get_tree().get_nodes_in_group("humanos"):
		if not is_instance_valid(h) or not "estado" in h or not h.has_method("puede_verme"):
			continue
		var e = h.estado
		var est = h.Estado
		if e == est.PERSEGUIR or e == est.ATACAR:
			return 2
		if e == est.SOSPECHA or e == est.BUSCAR or e == est.MIRAR:
			maximo = 1
	return maximo

func _suavizar(actual: float, objetivo: float, k: float, delta: float) -> float:
	var v = lerpf(actual, objetivo, 1.0 - exp(-k * delta))
	return 0.0 if v < 0.0006 and objetivo == 0.0 else v

func _aplicar(p: AudioStreamPlayer, ganancia: float):
	if p.stream == null:
		return
	if ganancia <= 0.0006:
		if p.playing and not p.stream_paused:
			p.stream_paused = true
		p.volume_db = -80.0
		return
	if not p.playing:
		p.play()
	if p.stream_paused:
		p.stream_paused = false
	p.volume_db = linear_to_db(ganancia)
