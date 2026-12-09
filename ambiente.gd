extends Node

# Clase 9: el sonido del edificio. Nunca hay silencio del todo:
#  - un zumbido de fondo (tubos fluorescentes y aire acondicionado) que sube y baja,
#  - y cada tanto algo lejos: un golpe sordo, una puerta que chirría, pasos que
#    corren, un quejido. No pasa nada... pero suena como si fuera a pasar.
# Más tensión (Pulso.amenaza) = el zumbido baja de volumen y el corazón manda.
# Todo se genera aquí (no hay .ogg), igual que el latido de sonidos.gd.

const MUESTRAS = 22050

@export var volumen_fondo = -20.0
@export var volumen_sustos = -14.0
@export var espera_min = 7.0
@export var espera_max = 18.0

var fondo: AudioStreamPlayer
var sustos: AudioStreamPlayer
var sonidos = []
var reloj = 5.0

func _ready():
	fondo = AudioStreamPlayer.new()
	fondo.stream = zumbido()
	fondo.volume_db = volumen_fondo
	add_child(fondo)
	fondo.play()
	sustos = AudioStreamPlayer.new()
	add_child(sustos)
	sonidos = [golpe_lejano(), chirrido(), pasos(), quejido()]
	reloj = randf_range(3.0, espera_min)

func _process(delta):
	fondo.volume_db = lerpf(fondo.volume_db, volumen_fondo - 6.0 * Pulso.amenaza, 1.0 - exp(-2.0 * delta))
	reloj -= delta
	if reloj <= 0.0:
		reloj = randf_range(espera_min, espera_max)
		sustos.stream = sonidos.pick_random()
		sustos.volume_db = volumen_sustos + randf_range(-6.0, 0.0)
		sustos.pitch_scale = randf_range(0.85, 1.1)
		sustos.play()

static func a_wav(valores: PackedFloat32Array, bucle = false) -> AudioStreamWAV:
	var datos = PackedByteArray()
	datos.resize(valores.size() * 2)
	for i in valores.size():
		datos.encode_s16(i * 2, int(clampf(valores[i], -1.0, 1.0) * 30000.0))
	var w = AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = MUESTRAS
	w.data = datos
	if bucle:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = valores.size()
	return w

# 4 s que se repiten sin corte: todas las frecuencias dan vueltas enteras en 4 s.
static func zumbido() -> AudioStreamWAV:
	var n = MUESTRAS * 4
	var v = PackedFloat32Array()
	v.resize(n)
	var ruido = 0.0
	for i in n:
		var t = float(i) / MUESTRAS
		var ola = 0.75 + 0.25 * sin(TAU * 0.25 * t)
		var grave = sin(TAU * 55.0 * t) * 0.35 + sin(TAU * 110.5 * t) * 0.25
		var tubo = signf(sin(TAU * 100.0 * t)) * 0.04 + sin(TAU * 200.0 * t) * 0.05
		ruido = lerpf(ruido, randf() * 2.0 - 1.0, 0.05)
		v[i] = (grave * ola + tubo + ruido * 0.25) * 0.5
	return a_wav(v, true)

static func golpe_lejano() -> AudioStreamWAV:
	var n = int(MUESTRAS * 1.2)
	var v = PackedFloat32Array()
	v.resize(n)
	var ruido = 0.0
	for i in n:
		var t = float(i) / MUESTRAS
		ruido = lerpf(ruido, randf() * 2.0 - 1.0, 0.08)
		var golpe = (sin(TAU * 58.0 * t) * 0.8 + ruido * 0.9) * exp(-t * 7.0)
		var eco = (sin(TAU * 55.0 * (t - 0.28)) + ruido) * exp(-maxf(t - 0.28, 0.0) * 8.0) * 0.35 * (1.0 if t > 0.28 else 0.0)
		v[i] = (golpe + eco) * 0.8
	return a_wav(v)

static func chirrido() -> AudioStreamWAV:
	var n = int(MUESTRAS * 1.6)
	var v = PackedFloat32Array()
	v.resize(n)
	var fase = 0.0
	for i in n:
		var t = float(i) / MUESTRAS
		var hz = 640.0 - 180.0 * t + 25.0 * sin(TAU * 9.0 * t)
		fase += TAU * hz / MUESTRAS
		var env = minf(t / 0.15, 1.0) * exp(-t * 1.6)
		v[i] = (sin(fase) * 0.5 + sin(fase * 2.01) * 0.25 + sin(fase * 3.03) * 0.12) * env * 0.5
	return a_wav(v)

static func pasos() -> AudioStreamWAV:
	var n = int(MUESTRAS * 2.0)
	var v = PackedFloat32Array()
	v.resize(n)
	var ruido = 0.0
	for i in n:
		var t = float(i) / MUESTRAS
		var s = 0.0
		for k in 7:
			var x = t - k * 0.26
			if x >= 0.0:
				s += (sin(TAU * 90.0 * x) * 0.6 + (randf() - 0.5)) * exp(-x * 35.0) * (1.0 - k * 0.12)
		ruido = lerpf(ruido, s, 0.3)
		v[i] = ruido * 0.6
	return a_wav(v)

static func quejido() -> AudioStreamWAV:
	var n = int(MUESTRAS * 2.4)
	var v = PackedFloat32Array()
	v.resize(n)
	var fase = 0.0
	for i in n:
		var t = float(i) / MUESTRAS
		var hz = 110.0 + 20.0 * sin(TAU * 0.6 * t) - 18.0 * t
		fase += TAU * hz / MUESTRAS
		var env = minf(t / 0.4, 1.0) * maxf(1.0 - t / 2.4, 0.0)
		# Diente de sierra suave (pocos armónicos) con un "formante" que abre y cierra.
		var voz = 0.0
		for h in range(1, 7):
			voz += sin(fase * h) / h * (1.0 + 0.8 * sin(TAU * 1.2 * t + h))
		v[i] = voz * env * 0.18
	return a_wav(v)
