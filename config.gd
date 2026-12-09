extends Node

# Autoload "Config": volumen general y pantalla completa.
# Se guarda en user://config.cfg y se aplica al arrancar el juego.

const ARCHIVO = "user://config.cfg"

var volumen: float = 1.0
var pantalla_completa: bool = false

func _ready():
	cargar()
	aplicar_volumen(volumen, false)
	if not OS.has_feature("web") and pantalla_completa:
		aplicar_pantalla(true, false)

func aplicar_volumen(valor: float, persistir: bool = true):
	volumen = clampf(valor, 0.0, 1.0)
	var bus = AudioServer.get_bus_index("Master")
	if bus >= 0:
		AudioServer.set_bus_mute(bus, volumen <= 0.001)
		if volumen > 0.001:
			AudioServer.set_bus_volume_db(bus, linear_to_db(volumen))
	if persistir:
		guardar()

func aplicar_pantalla(completa: bool, persistir: bool = true):
	pantalla_completa = completa
	var modo = DisplayServer.WINDOW_MODE_FULLSCREEN if pantalla_completa else DisplayServer.WINDOW_MODE_WINDOWED
	DisplayServer.window_set_mode(modo)
	if persistir:
		guardar()

func restablecer():
	aplicar_volumen(1.0, false)
	aplicar_pantalla(false, false)
	guardar()

func guardar():
	var cfg = ConfigFile.new()
	cfg.set_value("audio", "volumen", volumen)
	cfg.set_value("video", "pantalla_completa", pantalla_completa)
	cfg.save(ARCHIVO)

func cargar():
	var cfg = ConfigFile.new()
	if cfg.load(ARCHIVO) != OK:
		return
	volumen = clampf(float(cfg.get_value("audio", "volumen", 1.0)), 0.0, 1.0)
	pantalla_completa = bool(cfg.get_value("video", "pantalla_completa", false))
