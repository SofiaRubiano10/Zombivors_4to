extends Node

# Autoload "Controles": las teclas que el jugador eligió en el menú (CONTROLES).
# Al arrancar guarda las teclas de fábrica (las de project.godot) y aplica las que
# haya en user://controles.cfg. Cada acción tiene dos teclas: principal y
# alternativa (por ejemplo W y la flecha arriba). Los mandos no se tocan.
# El HUD pregunta aquí cómo se llama la tecla de una acción (nombre("embestir")),
# así los textos dicen la tecla que de verdad hay que pulsar.

signal cambiaron

const ARCHIVO = "user://controles.cfg"
# Las que se pueden cambiar, en el orden del menú. La pausa (Esc) queda fija:
# es la misma tecla que cierra los menús.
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

var fabrica = {}

func _ready():
	for par in ACCIONES:
		fabrica[par[0]] = teclas_de(par[0])
	cargar()

# Las teclas (físicas) de una acción: [principal, alternativa]; 0 si no hay.
func teclas_de(accion) -> Array:
	var lista = []
	if InputMap.has_action(accion):
		for e in InputMap.action_get_events(accion):
			if e is InputEventKey:
				lista.append(e.physical_keycode if e.physical_keycode != 0 else e.keycode)
	while lista.size() < 2:
		lista.append(0)
	return lista.slice(0, 2)

func poner(accion, teclas):
	for e in InputMap.action_get_events(accion):
		if e is InputEventKey:
			InputMap.action_erase_event(accion, e)
	for codigo in teclas:
		if codigo != 0:
			var e = InputEventKey.new()
			e.physical_keycode = codigo
			InputMap.action_add_event(accion, e)

# Cambia una tecla. Si ya la usaba otra acción, se la quita (no hay teclas dobles).
# Devuelve el nombre de la acción que la perdió, o "".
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
	for par in ACCIONES:
		cfg.set_value("teclas", par[0], teclas_de(par[0]))
	cfg.save(ARCHIVO)

func cargar():
	var cfg = ConfigFile.new()
	if cfg.load(ARCHIVO) != OK:
		return
	for par in ACCIONES:
		var teclas = cfg.get_value("teclas", par[0], null)
		if teclas is Array and teclas.size() == 2:
			poner(par[0], teclas)

# "ESPACIO", "E", "SHIFT"... de la tecla principal (o la alternativa) de una acción.
func nombre(accion, indice = 0) -> String:
	var t = teclas_de(accion)
	var codigo = t[indice] if t[indice] != 0 else t[1 - indice]
	return nombre_tecla(codigo)

static func nombre_tecla(codigo) -> String:
	if codigo == 0:
		return "—"
	var local = DisplayServer.keyboard_get_keycode_from_physical(codigo)
	var texto = OS.get_keycode_string(local if local != 0 else codigo)
	return NOMBRES.get(texto, texto.to_upper())

# "WASD" si las de moverse son las de siempre; si no, las cuatro teclas.
func nombre_moverse() -> String:
	var n = ""
	for a in ["move_up", "move_left", "move_down", "move_right"]:
		n += nombre(a)
	return "WASD" if n == "WASD" else "%s %s %s %s" % [nombre("move_up"), nombre("move_left"), nombre("move_down"), nombre("move_right")]
