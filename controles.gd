extends Node

# Autoload "Controles": teclas y botones de mouse que el jugador eligió en el menú (CONTROLES).
# Feedback A7: controles repartidos en ambas manos por defecto (WASD para moverse;
# embestir en Clic Izq. / J, comer/morder en Clic Der. / E, correr en Shift / K).
# Codificación compacta en config:
#   > 0  -> código físico de tecla (Key)
#   < 0  -> botón de mouse (-MouseButton, p. ej. -1 = izq., -2 = der.)
#   == 0 -> sin asignar

signal cambiaron

const ARCHIVO = "user://controles.cfg"
const VERSION = 2
const BOTONES_MOUSE_VALIDOS = [
	MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE,
	MOUSE_BUTTON_XBUTTON1, MOUSE_BUTTON_XBUTTON2,
]
const ACCIONES = [
	["move_up", "Avanzar"],
	["move_down", "Retroceder"],
	["move_left", "Izquierda"],
	["move_right", "Derecha"],
	["correr", "Correr (ruido y vida)"],
	["interactuar", "Comer / morder"],
	["embestir", "Embestida"],
]
const NOMBRES = {
	"Space": "ESPACIO", "Shift": "SHIFT", "Ctrl": "CTRL", "Alt": "ALT", "Escape": "ESC",
	"Enter": "ENTER", "Tab": "TAB", "Backspace": "BORRAR", "Up": "ARRIBA", "Down": "ABAJO",
	"Left": "IZQUIERDA", "Right": "DERECHA", "CapsLock": "MAYÚS",
}
const NOMBRES_MOUSE = {
	MOUSE_BUTTON_LEFT: "CLIC IZQ.",
	MOUSE_BUTTON_RIGHT: "CLIC DER.",
	MOUSE_BUTTON_MIDDLE: "CLIC MED.",
	MOUSE_BUTTON_XBUTTON1: "MOUSE 4",
	MOUSE_BUTTON_XBUTTON2: "MOUSE 5",
}
const CORTOS_MOUSE = {
	MOUSE_BUTTON_LEFT: "IZQ",
	MOUSE_BUTTON_RIGHT: "DER",
	MOUSE_BUTTON_MIDDLE: "MED",
	MOUSE_BUTTON_XBUTTON1: "M4",
	MOUSE_BUTTON_XBUTTON2: "M5",
}

var fabrica = {}

func _ready():
	for par in ACCIONES:
		fabrica[par[0]] = teclas_de(par[0])
	cargar()

func codigo_mouse(boton: int) -> int:
	return -boton if boton in BOTONES_MOUSE_VALIDOS else 0

# Las entradas de una acción: [principal, alternativa]; 0 si no hay.
func teclas_de(accion) -> Array:
	var lista = []
	if InputMap.has_action(accion):
		for e in InputMap.action_get_events(accion):
			if e is InputEventKey:
				lista.append(e.physical_keycode if e.physical_keycode != 0 else e.keycode)
			elif e is InputEventMouseButton and e.button_index in BOTONES_MOUSE_VALIDOS:
				lista.append(-e.button_index)
	while lista.size() < 2:
		lista.append(0)
	return lista.slice(0, 2)

func poner(accion, codigos):
	for e in InputMap.action_get_events(accion):
		if e is InputEventKey or e is InputEventMouseButton:
			InputMap.action_erase_event(accion, e)
	for codigo in codigos:
		var c = int(codigo)
		if c > 0:
			var e = InputEventKey.new()
			e.physical_keycode = c
			InputMap.action_add_event(accion, e)
		elif c < 0 and (-c) in BOTONES_MOUSE_VALIDOS:
			var m = InputEventMouseButton.new()
			m.button_index = -c
			InputMap.action_add_event(accion, m)

# Cambia una tecla o botón de mouse. Si ya lo usaba otra acción, se lo quita.
func cambiar(accion, indice, codigo) -> String:
	var quitada = ""
	for par in ACCIONES:
		var otras = teclas_de(par[0])
		for i in 2:
			if otras[i] == codigo and not (par[0] == accion and i == indice):
				otras[i] = 0
				poner(par[0], otras)
				quitada = par[1]
	var teclas = teclas_de(accion)
	teclas[indice] = codigo
	poner(accion, teclas)
	guardar()
	cambiaron.emit()
	return quitada

func restablecer():
	for accion in fabrica:
		poner(accion, fabrica[accion])
	guardar()
	cambiaron.emit()

func guardar():
	var cfg = ConfigFile.new()
	cfg.set_value("meta", "version", VERSION)
	for par in ACCIONES:
		cfg.set_value("teclas", par[0], teclas_de(par[0]))
	cfg.save(ARCHIVO)

func cargar():
	var cfg = ConfigFile.new()
	if cfg.load(ARCHIVO) != OK:
		return
	# Si había una config anterior a A7 (todo a la izquierda), adopta los controles nuevos.
	if int(cfg.get_value("meta", "version", 1)) < VERSION:
		guardar()
		return
	for par in ACCIONES:
		var teclas = cfg.get_value("teclas", par[0], null)
		if teclas is Array and teclas.size() == 2:
			poner(par[0], teclas)

func nombre(accion, indice = 0) -> String:
	var t = teclas_de(accion)
	var codigo = t[indice] if t[indice] != 0 else t[1 - indice]
	return nombre_tecla(codigo)

func nombre_corto(accion) -> String:
	var t = teclas_de(accion)
	var codigo = int(t[0] if t[0] != 0 else t[1])
	if codigo < 0:
		return CORTOS_MOUSE.get(-codigo, "RAT")
	var txt = nombre_tecla(codigo)
	return txt.substr(0, 3) if txt.length() > 3 else txt

# Muestra principal y alternativa cuando ambas existen (ej. "CLIC DER. / E").
func nombre_combo(accion) -> String:
	var t = teclas_de(accion)
	var partes: Array[String] = []
	for c in t:
		if int(c) != 0:
			partes.append(nombre_tecla(c))
	return " / ".join(partes) if partes.size() > 0 else "—"

func nombre_tecla(codigo) -> String:
	var c = int(codigo)
	if c == 0:
		return "—"
	if c < 0:
		return NOMBRES_MOUSE.get(-c, "MOUSE %d" % -c)
	var local = 0 if DisplayServer.get_name() == "headless" else DisplayServer.keyboard_get_keycode_from_physical(c)
	var texto = OS.get_keycode_string(local if local != 0 else c)
	return NOMBRES.get(texto, texto.to_upper())

func nombre_moverse() -> String:
	var n = ""
	for a in ["move_up", "move_left", "move_down", "move_right"]:
		n += nombre(a)
	return "WASD" if n == "WASD" else "%s %s %s %s" % [nombre("move_up"), nombre("move_left"), nombre("move_down"), nombre("move_right")]
