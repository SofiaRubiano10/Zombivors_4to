extends Node3D

# El edificio: carga el piso en el que va la run (pisos/piso_N.tscn, N = Partida.zona)
# y deja al zombi en su Inicio y a la cámara con los límites de ese piso.
# Va primero en main.tscn: así el mapa ya existe cuando arrancan la navegación,
# la Zona, los humanos y la cámara.
# Los pisos crecen: el 1 es una oficina chica y el 5 un piso entero.

const RUTA = "res://pisos/piso_%d.tscn"
const TOTAL = 5

# Para probar un piso en concreto sin jugar los anteriores (0 = el de la run).
@export var forzar_piso = 0
@export var jugador: NodePath = ^"../Personaje"
@export var camara: NodePath = ^"../Camera3D"

var piso: Piso = null

func _ready():
	var n = forzar_piso if forzar_piso > 0 else Partida.zona
	n = clampi(n, 1, TOTAL)
	piso = load(RUTA % n).instantiate()
	piso.name = "Piso"
	add_child(piso)
	var pj = get_node_or_null(jugador)
	if pj != null:
		pj.global_position = piso.inicio()
	var cam = get_node_or_null(camara)
	if cam != null:
		cam.limite_min = piso.limite_min
		cam.limite_max = piso.limite_max
	print("edificio: piso ", n, " (", piso.scene_file_path, ")")
