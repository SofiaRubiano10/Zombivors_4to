extends CanvasLayer

# Clase 9: la vista del zombi (vista_zombi.gdshader) encima de la cámara y del HUD.
# Es una CanvasLayer en main.tscn justo después del HUD: misma capa (1) y Godot
# ordena las capas iguales por su lugar en el árbol, así que se dibuja sobre el HUD
# y debajo de los menús (mutaciones, fin de la run, pausa), que vienen después y
# quedan limpios.
# Lee el Pulso (el corazón cuando te persiguen) y la Salud del zombi (poca vida y
# golpes) y se los pasa al shader.

@export var desaturar = 0.25
@export var grano = 0.05

var material: ShaderMaterial = null
var rect: ColorRect = null
var dolor = 0.0
var herida = 0.0
var pudricion = 0.0
var salud = null

func _ready():
	# Copia el viewport (mundo 3D turbio de capa 0 + HUD nítido) antes de leer hint_screen_texture.
	var copia = BackBufferCopy.new()
	copia.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	add_child(copia)
	rect = ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	material = ShaderMaterial.new()
	material.shader = preload("res://vista_zombi.gdshader")
	material.set_shader_parameter("desaturar", desaturar)
	material.set_shader_parameter("grano", grano)
	rect.material = material
	add_child(rect)
	conectar.call_deferred()

func conectar():
	var pj = get_tree().get_first_node_in_group("jugador")
	salud = pj.get_node_or_null("Salud") if pj != null else null
	if salud != null:
		salud.golpeado.connect(func(_d): dolor = 1.0)

func _process(delta):
	if material == null:
		return
	dolor = maxf(dolor - delta * 2.5, 0.0)
	var objetivo = 0.0
	var obj_pudricion = 0.2
	if salud != null:
		var frac = clampf(float(salud.vida) / maxf(1.0, salud.vida_inicial), 0.0, 1.0)
		obj_pudricion = 1.0 - frac
		objetivo = clampf(1.0 - frac * 2.5, 0.0, 1.0)
	herida = lerpf(herida, objetivo, 1.0 - exp(-3.0 * delta))
	pudricion = lerpf(pudricion, obj_pudricion, 1.0 - exp(-3.0 * delta))
	var tam = get_viewport().get_visible_rect().size
	material.set_shader_parameter("tiempo", Time.get_ticks_msec() / 1000.0)
	material.set_shader_parameter("amenaza", Pulso.amenaza)
	material.set_shader_parameter("golpe", Pulso.golpe)
	material.set_shader_parameter("herida", herida)
	material.set_shader_parameter("pudricion", pudricion)
	material.set_shader_parameter("dolor", dolor)
	material.set_shader_parameter("aspecto", tam.x / maxf(tam.y, 1.0))
