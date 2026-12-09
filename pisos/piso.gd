class_name Piso
extends Node3D

# Un piso del edificio (pisos/piso_1.tscn ... piso_5.tscn). Los arma la primera
# vez herramientas/generar_pisos.py; después se editan a mano en Godot.
# El piso trae su mapa (suelo, muros, niebla, muebles, manchas, lámparas) y unos
# Marker3D que dicen dónde puede ir cada cosa. La Zona los lee al empezar:
#  - Puntos/Inicio: donde aparece el zombi.
#  - Puntos/Comida, Puntos/Salida, Puntos/Trampas: lugares posibles (se sortean).
#  - Puntos/Entradas: por dónde puede llegar el cazador.
#  - Rutas/Humanos/RutaN y Rutas/Tiradores/RutaN: los puntos de cada patrulla, en orden.
# Para mover algo basta con arrastrar el Marker3D en el editor.

@export var numero = 1
# Hasta dónde puede ir la cámara (x, z): el borde del mapa menos un margen.
@export var limite_min = Vector2(-10, -10)
@export var limite_max = Vector2(10, 10)

# Puertas detectadas al cargar el piso (usadas por los marcos A3 y el minimapa A5).
var puertas_detectadas: Array = []

func _ready():
	puertas_detectadas = MarcosPuertas.construir(self)

func inicio() -> Vector3:
	var m = get_node_or_null("Puntos/Inicio")
	return m.global_position if m != null else Vector3.ZERO

# Las posiciones (x, z) de los Marker3D de un grupo de Puntos.
func puntos(grupo: String) -> Array:
	var lista = []
	var nodo = get_node_or_null("Puntos/" + grupo)
	if nodo != null:
		for m in nodo.get_children():
			if m is Node3D:
				lista.append(Vector2(m.global_position.x, m.global_position.z))
	return lista

# Cada ruta es una lista de puntos (x, z) en el orden de sus hijos.
func rutas(grupo: String) -> Array:
	var lista = []
	var nodo = get_node_or_null("Rutas/" + grupo)
	if nodo != null:
		for ruta in nodo.get_children():
			var r = []
			for m in ruta.get_children():
				if m is Node3D:
					r.append(Vector2(m.global_position.x, m.global_position.z))
			if r.size() > 0:
				lista.append(r)
	return lista
