class_name BordeRojo
extends RefCounted

# Clase 6 - Criterio visual 1 (María Sofía): pone el borde brillante (borde_rojo.gdshader)
# a todas las mallas de un nodo. Las trampas comparten un solo material rojo (poner);
# los humanos usan una copia propia (poner_propio) para cambiar de color según su estado
# (rojo: te vio, amarillo: aturdido, verde: se puede comer).

static var material: ShaderMaterial = null
static var propios: Array = []
static var ultima_pos: Vector3 = Vector3.ZERO

static func poner(nodo: Node) -> void:
	if material == null:
		material = _crear_material()
	_aplicar(nodo, material)

static func poner_propio(nodo: Node) -> ShaderMaterial:
	var copia = _crear_material()
	propios.append(weakref(copia))
	_aplicar(nodo, copia)
	return copia

static func _crear_material() -> ShaderMaterial:
	var m = ShaderMaterial.new()
	m.shader = preload("res://borde_rojo.gdshader")
	m.set_shader_parameter("jugador", ultima_pos)
	return m

static func _aplicar(nodo: Node, mat: ShaderMaterial) -> void:
	for malla in nodo.find_children("*", "MeshInstance3D", true, false):
		malla.material_overlay = mat

static func seguir(posicion: Vector3) -> void:
	ultima_pos = posicion
	if material != null:
		material.set_shader_parameter("jugador", posicion)
	for i in range(propios.size() - 1, -1, -1):
		var m = propios[i].get_ref()
		if m == null:
			propios.remove_at(i)
		else:
			m.set_shader_parameter("jugador", posicion)
