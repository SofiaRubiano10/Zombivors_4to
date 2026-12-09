extends Node3D

# Raíz de los modelos de personaje (personaje/*.glb, hechos en Blender con
# herramientas/personajes_blender.py). glTF no guarda si una animación se repite:
# aquí se marcan las que van en bucle (caminar, correr, quieto, comer). Las demás
# (golpe, morir, recoger) se reproducen una vez.
const EN_BUCLE = ["idle", "walk", "sprint", "crouch"]
const PASOS_BRAZOS = 24

# Velocidad de cada animación, por si un modelo se ve muy rápido o muy lento.
@export var velocidad = 1.0
# Corrige los brazos cruzados del walk en personaje/zombi.glb (los extiende al frente).
@export var brazos_zombi_al_frente = false

func _ready():
	var anim = get_node_or_null("AnimationPlayer")
	if anim == null:
		return
	if brazos_zombi_al_frente:
		_corregir_brazos_walk(anim)
	anim.speed_scale = velocidad
	for nombre in EN_BUCLE:
		if anim.has_animation(nombre):
			anim.get_animation(nombre).loop_mode = Animation.LOOP_LINEAR
	if anim.has_animation("idle"):
		anim.play("idle")

# Recalcula UpperArm y LowerArm de "walk" usando la pose real de los hombros en cada
# instante del ciclo para que los brazos apunten hacia delante (+Z) en paralelo, con
# balanceo suave y sin cruzarse delante del pecho ni torcer las muñecas.
func _corregir_brazos_walk(anim: AnimationPlayer):
	if not anim.has_animation("walk") or not anim.has_animation_library(""):
		return
	var skels = find_children("*", "Skeleton3D", true, false)
	if skels.is_empty():
		return
	var skel: Skeleton3D = skels[0]
	var ruta_skel = String(anim.get_node(anim.root_node).get_path_to(skel))
	var lib: AnimationLibrary = anim.get_animation_library("").duplicate(true)
	anim.remove_animation_library("")
	anim.add_animation_library("", lib)
	var walk: Animation = lib.get_animation("walk")
	var largo = walk.length
	if largo <= 0.001:
		return

	var lados = [
		{"sup": "UpperArm.L", "inf": "LowerArm.L", "padre": "Shoulder.L", "signo": 1.0, "desf": 0.0},
		{"sup": "UpperArm.R", "inf": "LowerArm.R", "padre": "Shoulder.R", "signo": -1.0, "desf": PI},
	]
	var tiempos: Array[float] = []
	var claves := {}
	for l in lados:
		claves[l.sup] = []
		claves[l.inf] = []

	anim.play("walk")
	for i in range(PASOS_BRAZOS + 1):
		var frac = float(i) / PASOS_BRAZOS
		var t = largo * frac
		tiempos.append(t)
		anim.seek(0.0 if i == PASOS_BRAZOS else t, true)
		skel.force_update_all_bone_transforms()
		var fase = 0.0 if i == PASOS_BRAZOS else frac * TAU
		for l in lados:
			var idx_padre = skel.find_bone(l.padre)
			if idx_padre < 0:
				continue
			var b_padre = skel.get_bone_global_pose(idx_padre).basis.orthonormalized()
			var s: float = l.signo
			var ang: float = fase + l.desf
			var dir_sup = Vector3(s * (0.14 + 0.04 * cos(ang)), -0.44 + 0.14 * sin(ang), 0.89).normalized()
			var dir_inf = Vector3(s * 0.06, -0.34 + 0.12 * sin(ang - 0.6), 0.94).normalized()
			var b_sup = _basis_brazo(dir_sup)
			var b_inf = _basis_brazo(dir_inf)
			var q_sup = (b_padre.inverse() * b_sup).get_rotation_quaternion().normalized()
			var q_inf = (b_sup.inverse() * b_inf).get_rotation_quaternion().normalized()
			claves[l.sup].append(_alinear_quat(claves[l.sup], q_sup))
			claves[l.inf].append(_alinear_quat(claves[l.inf], q_inf))
	anim.stop()

	for hueso in claves:
		var lista: Array = claves[hueso]
		if lista.is_empty():
			continue
		var ruta = NodePath(ruta_skel + ":" + hueso)
		var pista = walk.find_track(ruta, Animation.TYPE_ROTATION_3D)
		if pista < 0:
			pista = walk.add_track(Animation.TYPE_ROTATION_3D)
			walk.track_set_path(pista, ruta)
		for k in range(walk.track_get_key_count(pista) - 1, -1, -1):
			walk.track_remove_key(pista, k)
		walk.track_set_interpolation_type(pista, Animation.INTERPOLATION_LINEAR)
		for i in lista.size():
			walk.rotation_track_insert_key(pista, tiempos[i], lista[i])

static func _basis_brazo(dir_largo: Vector3) -> Basis:
	var ey = dir_largo.normalized()
	var ex = ey.cross(Vector3.UP).normalized()
	var ez = ex.cross(ey).normalized()
	return Basis(ex, ey, ez).orthonormalized()

static func _alinear_quat(previas: Array, q: Quaternion) -> Quaternion:
	if not previas.is_empty() and previas[-1].dot(q) < 0.0:
		return -q
	return q
