class_name MarcosPuertas
extends RefCounted

# Feedback A3 (Paredes): las paredes mantienen su distance_fade al acercarse la cámara,
# pero cada puerta o entrada detectada en Mapa/Muros recibe un marco metálico con tiras
# luminosas y umbral en el suelo SIN distance_fade para que nunca desaparezca.
# No crea colisiones: no altera la física ni la malla de navegación.

const ANCHO_MIN = 0.7
const ANCHO_MAX = 4.2
const GROSOR_JAMBA = 0.14
const ALTO_DINTEL = 0.18
const EXTRA_PROF = 0.12
const COLOR_MARCO = Color(0.30, 0.29, 0.26)
const COLOR_BRILLO = Color(0.95, 0.87, 0.66)

static func construir(piso: Node3D) -> Array:
	var puertas: Array = []
	var nodo_muros = piso.get_node_or_null("Mapa/Muros")
	if nodo_muros == null:
		return puertas
	var viejo = piso.get_node_or_null("Mapa/MarcosPuertas")
	if viejo != null:
		viejo.queue_free()

	var segs_h := {}
	var segs_v := {}
	for muro in nodo_muros.get_children():
		var rect_y = _leer_muro(muro)
		if rect_y.is_empty():
			continue
		var pos: Vector3 = rect_y.pos
		var tam: Vector3 = rect_y.tam
		if tam.x >= tam.z:
			var clave = roundf(pos.z * 2.0) / 2.0
			if not segs_h.has(clave):
				segs_h[clave] = []
			segs_h[clave].append({"a": pos.x - tam.x * 0.5, "b": pos.x + tam.x * 0.5, "prof": tam.z, "alto": tam.y, "eje": pos.z})
		else:
			var clave = roundf(pos.x * 2.0) / 2.0
			if not segs_v.has(clave):
				segs_v[clave] = []
			segs_v[clave].append({"a": pos.z - tam.z * 0.5, "b": pos.z + tam.z * 0.5, "prof": tam.x, "alto": tam.y, "eje": pos.x})

	var contenedor = Node3D.new()
	contenedor.name = "MarcosPuertas"
	piso.get_node("Mapa").add_child(contenedor)

	var mat_marco = StandardMaterial3D.new()
	mat_marco.albedo_color = COLOR_MARCO
	mat_marco.metallic = 0.35
	mat_marco.roughness = 0.45
	mat_marco.emission_enabled = true
	mat_marco.emission = Color(0.42, 0.38, 0.30)
	mat_marco.emission_energy_multiplier = 0.35
	mat_marco.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_DISABLED

	var mat_brillo = StandardMaterial3D.new()
	mat_brillo.albedo_color = COLOR_BRILLO
	mat_brillo.roughness = 0.2
	mat_brillo.emission_enabled = true
	mat_brillo.emission = COLOR_BRILLO
	mat_brillo.emission_energy_multiplier = 1.65
	mat_brillo.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_DISABLED

	var mat_umbral = StandardMaterial3D.new()
	mat_umbral.albedo_color = Color(COLOR_BRILLO, 0.72)
	mat_umbral.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_umbral.roughness = 0.25
	mat_umbral.emission_enabled = true
	mat_umbral.emission = COLOR_BRILLO
	mat_umbral.emission_energy_multiplier = 1.35
	mat_umbral.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_DISABLED

	_procesar_eje(segs_h, segs_v, true, contenedor, puertas, mat_marco, mat_brillo, mat_umbral)
	_procesar_eje(segs_v, segs_h, false, contenedor, puertas, mat_marco, mat_brillo, mat_umbral)
	return puertas

static func _leer_muro(muro: Node) -> Dictionary:
	if not (muro is Node3D):
		return {}
	for hijo in muro.get_children():
		if hijo is MeshInstance3D and hijo.mesh is BoxMesh:
			var tam: Vector3 = hijo.mesh.size * hijo.scale * muro.scale
			return {"pos": muro.position + hijo.position, "tam": tam}
	return {}

static func _procesar_eje(grupos: Dictionary, cruces: Dictionary, horizontal: bool,
		contenedor: Node3D, puertas: Array, mat_marco: Material, mat_brillo: Material, mat_umbral: Material) -> void:
	for clave in grupos:
		var lista: Array = grupos[clave]
		lista.sort_custom(func(x, y): return x.a < y.a)
		for i in range(lista.size() - 1):
			var s1 = lista[i]
			var s2 = lista[i + 1]
			var ancho: float = s2.a - s1.b
			if ancho < ANCHO_MIN or ancho > ANCHO_MAX:
				continue
			var eje: float = (s1.eje + s2.eje) * 0.5
			if _bloqueada(s1.b, s2.a, eje, cruces):
				continue
			var centro_eje: float = (s1.b + s2.a) * 0.5
			var prof: float = maxf(s1.prof, s2.prof) + EXTRA_PROF
			var alto: float = maxf(s1.alto, s2.alto)
			var pos = Vector3(centro_eje, 0.0, eje) if horizontal else Vector3(eje, 0.0, centro_eje)
			puertas.append({"pos": pos, "ancho": ancho, "horizontal": horizontal})
			_crear_marco(contenedor, pos, ancho, alto, prof, horizontal, mat_marco, mat_brillo, mat_umbral)

static func _bloqueada(a: float, b: float, eje: float, cruces: Dictionary) -> bool:
	for clave in cruces:
		if clave > a + 0.15 and clave < b - 0.15:
			for seg in cruces[clave]:
				if seg.a <= eje and seg.b >= eje:
					return true
	return false

static func _crear_marco(padre: Node3D, pos: Vector3, ancho: float, alto: float, prof: float,
		horizontal: bool, mat_marco: Material, mat_brillo: Material, mat_umbral: Material) -> void:
	var marco = Node3D.new()
	marco.position = pos
	if not horizontal:
		marco.rotation.y = PI * 0.5
	padre.add_child(marco)

	var medio: float = ancho * 0.5 + GROSOR_JAMBA * 0.35
	for signo in [-1.0, 1.0]:
		_caja(marco, Vector3(GROSOR_JAMBA, alto + 0.04, prof),
			Vector3(signo * medio, (alto + 0.04) * 0.5, 0.0), mat_marco)
		# Tira luminosa en el borde interior de cada jamba.
		_caja(marco, Vector3(0.055, alto - 0.04, prof + 0.04),
			Vector3(signo * (ancho * 0.5 + 0.01), alto * 0.5, 0.0), mat_brillo)

	# Dintel superior sólido con franja brillante visible aunque la pared desaparezca.
	_caja(marco, Vector3(ancho + GROSOR_JAMBA * 1.9, ALTO_DINTEL, prof + 0.04),
		Vector3(0.0, alto - ALTO_DINTEL * 0.3, 0.0), mat_marco)
	_caja(marco, Vector3(ancho + 0.06, 0.075, prof + 0.08),
		Vector3(0.0, alto - ALTO_DINTEL + 0.02, 0.0), mat_brillo)
	# Línea luminosa superior para lectura rápida desde la vista isométrica.
	_caja(marco, Vector3(ancho + GROSOR_JAMBA * 1.9, 0.055, 0.12),
		Vector3(0.0, alto + 0.07, 0.0), mat_brillo)
	# Umbral luminoso a ras de suelo marcando claramente el paso entre salas.
	_caja(marco, Vector3(ancho, 0.03, prof * 0.72),
		Vector3(0.0, 0.02, 0.0), mat_umbral)

static func _caja(padre: Node3D, tam: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var m = MeshInstance3D.new()
	var box = BoxMesh.new()
	box.size = tam
	m.mesh = box
	m.position = pos
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	padre.add_child(m)
	return m
