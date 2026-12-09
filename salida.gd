extends Area3D

# Clase 2 - Tarea B (María Sofía): la salida del piso.
# Feedback A4: escalera de servicio bloqueada con reja/barrera de seguridad y candado
# que se levanta y se ilumina en verde cuando se completa la meta del nivel (y vuelve
# a cerrarse en rojo si se acaba el tiempo). Todos los materiales desactivan el
# distance_fade para que la salida nunca desaparezca al acercar la cámara.

const LETRERO = preload("res://decoracion/letrero_salida.glb")

@export var color_cerrada = Color(0.68, 0.14, 0.12)
@export var color_abierta = Color(0.18, 0.94, 0.38)
@export var color_tarde = Color(0.98, 0.16, 0.12)

var abierta = false
var tarde = false
var partida = null
var material = StandardMaterial3D.new()
var mat_franja = StandardMaterial3D.new()
var mat_haz = StandardMaterial3D.new()
var mat_candado = StandardMaterial3D.new()
var mats_peldanos: Array[StandardMaterial3D] = []
var luz: OmniLight3D = null
var haz: MeshInstance3D = null
var barrera: Node3D = null
var tween_barrera: Tween = null
var tiempo_pulso = 0.0
@onready var marca = $Marca

func _ready():
	add_to_group("salida")
	armar_escalera()
	aplicar_estado(color_cerrada, 0.85, 1.25, false, true, false)
	body_entered.connect(_al_entrar)
	# Diferido: la Partida entra a su grupo en su propio _ready().
	call_deferred("_conectar")

func armar_escalera():
	material.roughness = 0.45
	material.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_DISABLED
	if marca != null:
		marca.material_override = material

	var raiz = Node3D.new()
	raiz.name = "EscaleraServicio"
	# Orientada hacia la cámara diagonal (+6, +8, +6) para que se lean los peldaños y la reja.
	raiz.rotation.y = PI * 0.25
	add_child(raiz)

	var mat_base = _mat(Color(0.14, 0.15, 0.17), 0.2, 0.8)
	var mat_metal = _mat(Color(0.24, 0.26, 0.29), 0.55, 0.42)
	var mat_peldano = _mat(Color(0.32, 0.34, 0.37), 0.48, 0.46)
	var mat_fondo = _mat(Color(0.05, 0.06, 0.07), 0.1, 0.9)
	var mat_reja = _mat(Color(0.30, 0.31, 0.34), 0.65, 0.35)
	var mat_aviso_am = _mat(Color(0.92, 0.68, 0.14), 0.1, 0.35, Color(0.92, 0.68, 0.14), 0.45)
	var mat_aviso_ng = _mat(Color(0.09, 0.09, 0.10), 0.15, 0.6)

	# Plataforma base de acceso.
	_caja(raiz, Vector3(2.26, 0.06, 2.34), Vector3(0.0, 0.03, 0.0), mat_base)

	# 6 peldaños industriales ascendentes con borde luminoso frontal.
	mats_peldanos.clear()
	var cantidad = 6
	for i in cantidad:
		var alto = 0.16 * (i + 1)
		var fondo = 0.30
		var z = 0.72 - i * 0.26
		_caja(raiz, Vector3(1.82, alto, fondo), Vector3(0.0, alto * 0.5, z), mat_peldano)
		var mat_tira = _mat(color_cerrada, 0.15, 0.25, color_cerrada, 0.8)
		mats_peldanos.append(mat_tira)
		_caja(raiz, Vector3(1.78, 0.045, 0.055), Vector3(0.0, alto + 0.015, z + fondo * 0.5 - 0.015), mat_tira)

	# Descanso superior y fondo oscuro del hueco de escalera.
	_caja(raiz, Vector3(1.92, 1.02, 0.42), Vector3(0.0, 0.51, -0.84), mat_peldano)
	_caja(raiz, Vector3(2.08, 2.75, 0.12), Vector3(0.0, 1.375, -1.06), mat_fondo)

	# Laterales inclinados y barandas de acero de la escalera de servicio.
	for sx in [-0.98, 0.98]:
		_caja(raiz, Vector3(0.11, 0.86, 0.11), Vector3(sx, 0.43, 0.86), mat_metal)
		_caja(raiz, Vector3(0.11, 1.45, 0.11), Vector3(sx, 0.725, 0.0), mat_metal)
		var pasamanos = _caja(raiz, Vector3(0.09, 0.09, 2.12), Vector3(sx, 1.38, -0.04), mat_metal)
		pasamanos.rotation.x = deg_to_rad(28.0)
		var faldilla = _caja(raiz, Vector3(0.08, 0.42, 2.08), Vector3(sx, 0.62, -0.02), mat_base)
		faldilla.rotation.x = deg_to_rad(28.0)
		# Pilares del marco superior de salida.
		_caja(raiz, Vector3(0.16, 2.78, 0.16), Vector3(sx * 1.04, 1.39, -0.96), mat_metal)

	# Dintel superior y franja luminosa de estado.
	_caja(raiz, Vector3(2.28, 0.20, 0.22), Vector3(0.0, 2.76, -0.96), mat_metal)
	mat_franja = _mat(color_cerrada, 0.15, 0.2, color_cerrada, 1.4)
	_caja(raiz, Vector3(1.98, 0.11, 0.16), Vector3(0.0, 2.60, -0.91), mat_franja)

	# Portal luminoso en el descanso superior (encendido al abrir o al cerrar tarde).
	mat_haz.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_haz.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_haz.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat_haz.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_DISABLED
	haz = _caja(raiz, Vector3(1.88, 1.68, 0.10), Vector3(0.0, 1.82, -0.92), mat_haz)

	# Letrero 3D de SALIDA encima del marco superior.
	var letrero = LETRERO.instantiate()
	letrero.position = Vector3(0.0, 3.05, -0.92)
	letrero.scale = Vector3.ONE * 1.45
	_sin_fade(letrero)
	raiz.add_child(letrero)

	# Barrera metálica de bloqueo al pie de la escalera (se sube y oculta al abrir).
	barrera = Node3D.new()
	barrera.name = "BarreraBloqueo"
	barrera.position = Vector3(0.0, 0.0, 0.90)
	raiz.add_child(barrera)
	# Reja vertical.
	for rx in [-0.72, -0.44, -0.16, 0.16, 0.44, 0.72]:
		_caja(barrera, Vector3(0.06, 1.45, 0.06), Vector3(rx, 0.76, 0.0), mat_reja)
	_caja(barrera, Vector3(1.96, 0.08, 0.09), Vector3(0.0, 1.46, 0.0), mat_reja)
	_caja(barrera, Vector3(1.96, 0.08, 0.09), Vector3(0.0, 0.18, 0.0), mat_reja)
	# Viga de precaución a franjas amarillas y negras.
	var franjas = 8
	var ancho_f = 1.94 / franjas
	for i in franjas:
		var fx = -0.97 + ancho_f * (i + 0.5)
		_caja(barrera, Vector3(ancho_f, 0.22, 0.12), Vector3(fx, 0.92, 0.02), mat_aviso_am if i % 2 == 0 else mat_aviso_ng)
	# Candado luminoso rojo en el centro de la barrera.
	mat_candado = _mat(color_cerrada, 0.25, 0.25, color_cerrada, 2.1)
	_caja(barrera, Vector3(0.30, 0.32, 0.16), Vector3(0.0, 0.88, 0.07), mat_candado)
	_caja(barrera, Vector3(0.20, 0.14, 0.07), Vector3(0.0, 1.10, 0.07), mat_reja)

	# Luz local encima de la escalera.
	luz = OmniLight3D.new()
	luz.position = Vector3(0.0, 2.25, 0.0)
	luz.omni_range = 7.5
	luz.omni_attenuation = 1.25
	add_child(luz)

func _mat(albedo: Color, metal: float, rug: float, emision: Color = Color.BLACK, brillo: float = 0.0) -> StandardMaterial3D:
	var m = StandardMaterial3D.new()
	m.albedo_color = albedo
	m.metallic = metal
	m.roughness = rug
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_DISABLED
	if brillo > 0.0:
		m.emission_enabled = true
		m.emission = emision
		m.emission_energy_multiplier = brillo
	return m

func _caja(padre: Node3D, tam: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var m = MeshInstance3D.new()
	var box = BoxMesh.new()
	box.size = tam
	m.mesh = box
	m.position = pos
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	padre.add_child(m)
	return m

func _sin_fade(nodo: Node):
	if nodo is MeshInstance3D and nodo.mesh != null:
		for i in nodo.mesh.get_surface_count():
			var orig = nodo.get_active_material(i)
			if orig is StandardMaterial3D:
				var copia = orig.duplicate()
				copia.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_DISABLED
				nodo.set_surface_override_material(i, copia)
	for hijo in nodo.get_children():
		_sin_fade(hijo)

func _process(delta):
	if not abierta and not tarde:
		return
	tiempo_pulso += delta
	var vel = 4.2 if abierta else 8.0
	var onda = 0.5 + 0.5 * sin(tiempo_pulso * vel)
	if luz != null:
		luz.light_energy = (3.2 if abierta else 3.5) + 1.5 * onda
	if haz != null:
		mat_haz.albedo_color.a = (0.20 if abierta else 0.24) + 0.16 * onda
	for i in mats_peldanos.size():
		if abierta:
			# Onda luminosa subiendo por los peldaños para invitar a salir.
			var paso = 0.5 + 0.5 * sin(tiempo_pulso * 6.5 - i * 0.85)
			mats_peldanos[i].emission_energy_multiplier = 1.2 + 2.2 * paso
		else:
			mats_peldanos[i].emission_energy_multiplier = 1.4 + 1.8 * onda

func _conectar():
	partida = get_tree().get_first_node_in_group("partida")
	if partida != null:
		partida.salida_abierta.connect(abrir)
		partida.salida_cerrada.connect(cerrar)

func abrir():
	abierta = true
	tarde = false
	aplicar_estado(color_abierta, 2.2, 4.0, true, false, true)
	# Si el zombi ya estaba encima cuando se abrió, también cuenta.
	for cuerpo in get_overlapping_bodies():
		_al_entrar(cuerpo)

func cerrar():
	abierta = false
	tarde = true
	aplicar_estado(color_tarde, 2.5, 4.2, true, true, true)

func aplicar_estado(color: Color, brillo: float, energia_luz: float, mostrar_haz: bool, bloqueada: bool, animar: bool):
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = brillo * 0.6
	mat_franja.albedo_color = color
	mat_franja.emission = color
	mat_franja.emission_energy_multiplier = brillo * 1.4
	mat_candado.albedo_color = color
	mat_candado.emission = color
	mat_candado.emission_energy_multiplier = brillo * 1.8
	for m in mats_peldanos:
		m.albedo_color = color
		m.emission = color
		m.emission_energy_multiplier = brillo
	mat_haz.albedo_color = Color(color.r, color.g, color.b, 0.26)
	if haz != null:
		haz.visible = mostrar_haz
	if luz != null:
		luz.light_color = color
		luz.light_energy = energia_luz
	_mover_barrera(bloqueada, animar)

func _mover_barrera(bloqueada: bool, animar: bool):
	if barrera == null:
		return
	if tween_barrera != null and tween_barrera.is_valid():
		tween_barrera.kill()
	if not animar:
		barrera.position.y = 0.0 if bloqueada else 2.2
		barrera.visible = bloqueada
		return
	barrera.visible = true
	tween_barrera = create_tween()
	if bloqueada:
		barrera.position.y = 2.0
		tween_barrera.tween_property(barrera, "position:y", 0.0, 0.32).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	else:
		tween_barrera.tween_property(barrera, "position:y", 2.2, 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		tween_barrera.tween_callback(func(): barrera.visible = false)

func _al_entrar(cuerpo):
	if partida != null and cuerpo.is_in_group("jugador"):
		partida.entrar_salida()
