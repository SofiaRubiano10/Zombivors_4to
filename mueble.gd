extends Node3D

# Un mueble de la oficina. Los modelos son del Furniture Kit de Kenney (CC0,
# https://kenney.nl/assets/furniture-kit), en la carpeta muebles/.
# Al empezar: pone el modelo centrado en este nodo, lo escala, le cambia los
# colores por los grises de nuestra paleta y, si es sólido, le arma una caja de
# choque del tamaño del modelo. Así en la escena solo hay que elegir el modelo,
# moverlo y girarlo.

@export var modelo: PackedScene
# Los modelos de Kenney vienen pequeños: con 2 un escritorio mide 1.5 m.
@export var escala = 2.0
# Sólido: choca con el zombi y el humano, y si es alto (más de 0.9 m) tapa la vista.
@export var solido = true
# Repintar: cambia los colores del modelo por los de la paleta (los de Kenney).
# La decoración hecha en Blender (decoracion/) ya trae sus colores: va en false.
@export var repintar = true
# Desvanecer: lo que va colgado en un muro se desvanece cerca de la cámara igual
# que el muro (si no, quedaría flotando cuando el muro se vuelve transparente).
@export var desvanecer = false

# Paleta (Clase 9): antes todo era gris y la oficina se veía vacía. Ahora la madera
# es madera, las telas tienen un color apagado y las plantas están medio secas.
# Sigue sin haber rojo ni amarillo fuertes: esos son del peligro y de la comida.
const COLORES = {
	"wood": Color("#6B5442"),
	"woodDark": Color("#4A3A2E"),
	"metal": Color("#7A7F86"),
	"metalMedium": Color("#5C6168"),
	"metalDark": Color("#3A3D43"),
	"carpet": Color("#3E5A5E"),
	"plant": Color("#56603A"),
}
const GRIS_POR_DEFECTO = Color("#4A4D54")

# Un material por color, compartido por todos los muebles.
static var materiales = {}

func _ready():
	if modelo == null:
		return
	var pieza = modelo.instantiate()
	add_child(pieza)
	pieza.scale = Vector3.ONE * escala
	var mallas = pieza.find_children("*", "MeshInstance3D", true, false)
	for m in mallas:
		if repintar:
			pintar(m)
		if desvanecer:
			desvanecer_cerca(m)
	# Centrar en x y z (los modelos traen el origen en una esquina) y dejarlo en el suelo.
	var caja = caja_local(mallas)
	var centro = caja.get_center()
	pieza.position = Vector3(-centro.x, -caja.position.y, -centro.z)
	if solido:
		armar_choque(caja.size)

func pintar(malla):
	for i in malla.mesh.get_surface_count():
		var original = malla.mesh.surface_get_material(i)
		var nombre = original.resource_name if original else ""
		malla.set_surface_override_material(i, material_para(nombre))

# Copia cada material con el mismo desvanecido que los muros (de 9.5 a 11 m).
func desvanecer_cerca(malla):
	for i in malla.mesh.get_surface_count():
		var original = malla.get_active_material(i)
		if original is BaseMaterial3D:
			var m = original.duplicate()
			m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
			m.distance_fade_min_distance = 9.5
			m.distance_fade_max_distance = 11.0
			malla.set_surface_override_material(i, m)

static func material_para(nombre):
	if not materiales.has(nombre):
		var m = StandardMaterial3D.new()
		m.albedo_color = COLORES.get(nombre, GRIS_POR_DEFECTO)
		m.roughness = 0.9
		materiales[nombre] = m
	return materiales[nombre]

# La caja que encierra todas las mallas, medida desde este nodo.
func caja_local(mallas):
	var caja = AABB()
	var primero = true
	var inversa = global_transform.affine_inverse()
	for m in mallas:
		var b = (inversa * m.global_transform) * m.get_aabb()
		caja = b if primero else caja.merge(b)
		primero = false
	return caja

# Capa 1 (mundo), como los muros: el zombi choca y el rayo de visión del humano
# se corta si el mueble es más alto que sus ojos.
func armar_choque(tam):
	var cuerpo = StaticBody3D.new()
	cuerpo.collision_layer = 1
	cuerpo.collision_mask = 0
	var forma = CollisionShape3D.new()
	var caja = BoxShape3D.new()
	caja.size = tam
	forma.shape = caja
	forma.position = Vector3(0, tam.y * 0.5, 0)
	cuerpo.add_child(forma)
	add_child(cuerpo)
