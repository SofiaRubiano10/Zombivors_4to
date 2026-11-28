# Arma los personajes de Zombivors en Blender y los exporta a personaje/*.glb.
#
# Base: "Ultimate Animated Character Pack" de Quaternius (CC0,
# https://opengameart.org/content/animated-characters-pack). Encima, en Blender:
#  - colores nuevos (piel, ropa, ojos que brillan) con la paleta del juego,
#  - accesorios modelados aquí mismo (corbata, gafeta, gafas, pistola, linterna,
#    visor, chaleco...) pegados a un hueso para que se muevan con el cuerpo,
#  - animaciones con personalidad hechas a partir de las del paquete: el zombi
#    camina encorvado con los brazos hacia delante, come agachado moviendo la
#    cabeza, el oficinista mira nervioso a los lados, el cazador avanza inclinado.
# Las animaciones salen con los nombres que ya usa el código (idle, walk, sprint,
# crouch, attack-melee-right, pick-up, interact-right, die, hit), así que los
# scripts no cambian.
#
# Uso (con Blender 4.4 o más nuevo, o el módulo bpy de pip):
#   blender -b -P herramientas/personajes_blender.py -- <carpeta Blends del paquete> <carpeta personaje/>
import bpy, bmesh, sys, math
from mathutils import Vector, Quaternion, Matrix
from bpy_extras import anim_utils

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[-2:]
ORIGEN, DESTINO = argv[0], argv[1]
SOLO = argv[2].split(",") if len(argv) > 2 else None


def lineal(hexa):
	h = hexa.lstrip("#")
	c = [int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]
	return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c) + (1.0,)


def material(nombre, hexa, rugosidad=0.8, emision=0.0, metal=0.0):
	m = bpy.data.materials.get(nombre) or bpy.data.materials.new(nombre)
	m.use_nodes = True
	b = m.node_tree.nodes.get("Principled BSDF")
	b.inputs["Base Color"].default_value = lineal(hexa)
	b.inputs["Roughness"].default_value = rugosidad
	b.inputs["Metallic"].default_value = metal
	if emision > 0.0:
		b.inputs["Emission Color"].default_value = lineal(hexa)
		b.inputs["Emission Strength"].default_value = emision
	else:
		b.inputs["Emission Strength"].default_value = 0.0
	return m


def recolorear(cuerpo, colores):
	for slot in cuerpo.material_slots:
		nombre = slot.material.name if slot.material else ""
		if nombre in colores:
			datos = colores[nombre]
			if isinstance(datos, str):
				datos = (datos,)
			slot.material = material("Z_" + nombre + "_" + cuerpo.name, *datos)


# ---------- Accesorios ----------

class Pieza:
	"""Una malla hecha de cajas y cilindros, pegada a un hueso (peso 1)."""

	def __init__(self, cuerpo, hueso):
		self.cuerpo = cuerpo
		self.hueso = hueso
		self.bm = bmesh.new()
		self.mats = []

	def _mat(self, m):
		if m not in self.mats:
			self.mats.append(m)
		return self.mats.index(m)

	def caja(self, centro, tam, mat, rot=(0, 0, 0)):
		r = bmesh.ops.create_cube(self.bm, size=1.0)
		vs = r["verts"]
		M = Matrix.Translation(Vector(centro)) @ Matrix.LocRotScale(None, _euler(rot), None) @ Matrix.Diagonal(Vector(tam)).to_4x4()
		bmesh.ops.transform(self.bm, matrix=M, verts=vs)
		self._caras(vs, mat)

	def cilindro(self, centro, radio, largo, mat, rot=(0, 0, 0), lados=10):
		r = bmesh.ops.create_cone(self.bm, cap_ends=True, segments=lados, radius1=radio, radius2=radio, depth=largo)
		vs = r["verts"]
		M = Matrix.Translation(Vector(centro)) @ Matrix.LocRotScale(None, _euler(rot), None)
		bmesh.ops.transform(self.bm, matrix=M, verts=vs)
		self._caras(vs, mat)

	def esfera(self, centro, radio, mat, escala=(1, 1, 1)):
		r = bmesh.ops.create_icosphere(self.bm, subdivisions=1, radius=radio)
		vs = r["verts"]
		M = Matrix.Translation(Vector(centro)) @ Matrix.Diagonal(Vector(escala)).to_4x4()
		bmesh.ops.transform(self.bm, matrix=M, verts=vs)
		self._caras(vs, mat)

	def _caras(self, vs, mat):
		idx = self._mat(mat)
		caras = {f for v in vs for f in v.link_faces}
		for f in caras:
			f.material_index = idx
			f.smooth = False

	def unir(self):
		malla = bpy.data.meshes.new("pieza")
		self.bm.to_mesh(malla)
		self.bm.free()
		ob = bpy.data.objects.new("pieza", malla)
		bpy.context.scene.collection.objects.link(ob)
		for m in self.mats:
			malla.materials.append(m)
		g = ob.vertex_groups.new(name=self.hueso)
		g.add(list(range(len(malla.vertices))), 1.0, "REPLACE")
		# El cuerpo tiene la transformación del objeto: la pieza se mide en el mundo.
		ob.matrix_world = Matrix.Identity(4)
		ob.data.transform(self.cuerpo.matrix_world.inverted())
		ob.matrix_world = self.cuerpo.matrix_world
		bpy.ops.object.select_all(action="DESELECT")
		ob.select_set(True)
		self.cuerpo.select_set(True)
		bpy.context.view_layer.objects.active = self.cuerpo
		bpy.ops.object.join()


def _euler(rot):
	from mathutils import Euler
	return Euler([math.radians(a) for a in rot]).to_quaternion()


# ---------- Animaciones ----------

def curvas(accion):
	return anim_utils.action_get_channelbag_for_slot(accion, accion.slots[0]).fcurves


def canal(accion, hueso, prop, n, rest):
	fcs = curvas(accion)
	ruta = 'pose.bones["%s"].%s' % (hueso, prop)
	lista = []
	for i in range(n):
		fc = fcs.find(ruta, index=i)
		if fc is None:
			fc = fcs.new(ruta, index=i, group_name=hueso)
			a, b = accion.frame_range
			fc.keyframe_points.insert(a, rest[i])
			fc.keyframe_points.insert(b, rest[i])
		lista.append(fc)
	return lista


def cuadros(fcs):
	return sorted({round(k.co.x, 3) for fc in fcs for k in fc.keyframe_points})


def reescribir(fcs, valores):
	"""valores: {cuadro: [v0, v1, ...]}. Deja una clave por cuadro en cada canal."""
	for i, fc in enumerate(fcs):
		while len(fc.keyframe_points):
			fc.keyframe_points.remove(fc.keyframe_points[0], fast=True)
		for f in sorted(valores):
			k = fc.keyframe_points.insert(f, valores[f][i], options={"FAST"})
			k.interpolation = "BEZIER"
			k.handle_left_type = k.handle_right_type = "AUTO_CLAMPED"
		fc.update()


def eje_local(arm, hueso, eje_mundo):
	rest = arm.data.bones[hueso].matrix_local.to_quaternion()
	return rest.inverted() @ Vector(eje_mundo)


def girar(accion, arm, hueso, eje_mundo, grados, extra=None, reemplazar=False, densidad=0):
	"""Gira un hueso sobre un eje del personaje (x izquierda, -y delante, z arriba).
	grados puede ser un número o una función del cuadro. extra(f) -> grados que se suman.
	reemplazar: ignora la rotación original (pose fija + extra)."""
	fcs = canal(accion, hueso, "rotation_quaternion", 4, (1, 0, 0, 0))
	eje = eje_local(arm, hueso, eje_mundo)
	fs = cuadros(fcs)
	if densidad:
		a, b = accion.frame_range
		fs = sorted(set(fs) | {a + (b - a) * i / densidad for i in range(densidad + 1)})
	nuevos = {}
	for f in fs:
		q = Quaternion([fc.evaluate(f) for fc in fcs])
		if reemplazar:
			q = Quaternion((1, 0, 0, 0))
		g = grados(f) if callable(grados) else grados
		if extra:
			g += extra(f)
		q = q @ Quaternion(eje, math.radians(g))
		nuevos[f] = list(q)
	reescribir(fcs, nuevos)


def mover(accion, arm, hueso, delta_mundo, densidad=0):
	"""Suma un desplazamiento (en metros del personaje) a la posición del hueso."""
	fcs = canal(accion, hueso, "location", 3, (0, 0, 0))
	rest = arm.data.bones[hueso].matrix_local.to_quaternion().inverted()
	fs = cuadros(fcs)
	if densidad:
		a, b = accion.frame_range
		fs = sorted(set(fs) | {a + (b - a) * i / densidad for i in range(densidad + 1)})
	nuevos = {}
	for f in fs:
		d = delta_mundo(f) if callable(delta_mundo) else delta_mundo
		v = Vector([fc.evaluate(f) for fc in fcs]) + rest @ Vector(d)
		nuevos[f] = list(v)
	reescribir(fcs, nuevos)


def estirar(accion, factor):
	for fc in curvas(accion):
		for k in fc.keyframe_points:
			k.co.x *= factor
			k.handle_left.x *= factor
			k.handle_right.x *= factor
		fc.update()
	a, b = accion.frame_range
	accion.frame_start, accion.frame_end = a * factor, b * factor
	accion.use_frame_range = True


def copiar(nombre_origen, nombre):
	a = bpy.data.actions[nombre_origen].copy()
	a.name = nombre
	a.use_fake_user = True
	return a


def onda(periodo, desfase=0.0):
	return lambda f: math.sin((f / periodo + desfase) * 2.0 * math.pi)


# ---------- Personajes ----------

DELANTE = (0, -1, 0)
X = (1, 0, 0)    # eje izquierda-derecha: girar sobre él inclina hacia delante/atrás
Z = (0, 0, 1)    # eje vertical: girar sobre él voltea a los lados
Y = (0, 1, 0)    # eje delante-atrás: girar sobre él ladea


def preparar(archivo):
	bpy.ops.wm.open_mainfile(filepath=archivo)
	for o in list(bpy.data.objects):
		if o.type in ("CAMERA", "LIGHT"):
			bpy.data.objects.remove(o)
	arm = [o for o in bpy.data.objects if o.type == "ARMATURE"][0]
	cuerpo = [o for o in bpy.data.objects if o.type == "MESH"][0]
	bpy.context.view_layer.objects.active = cuerpo
	return arm, cuerpo


def zombi(arm, cuerpo):
	recolorear(cuerpo, {
		"Skin": ("#7E9A6A", 0.9),
		"Clothes": ("#9FB2BC", 0.9),      # camisa de oficina sucia
		"DarkClothes": ("#3B4450", 0.9),
		"Pants": ("#34373F", 0.9),       # pantalón de vestir
		"Guts": ("#7A1212", 0.5),
		"Brain": ("#D98C9A", 0.4),
		"Bones": ("#E3D9BE", 0.7),
		"Face": ("#E8F27A", 0.5, 3.0),    # ojos que brillan
	})
	rojo = material("Z_corbata", "#8E1B1B", 0.6)
	sangre = material("Z_sangre", "#5C0B0B", 0.3)
	blanco = material("Z_gafete", "#E9E4D8", 0.7)
	cinta = material("Z_cinta", "#2C5F8A", 0.7)
	# Corbata floja y torcida, colgando del cuello.
	p = Pieza(cuerpo, "Torso")
	p.caja((0.05, -0.47, 1.98), (0.16, 0.06, 0.1), rojo, (0, 0, 8))
	p.caja((0.09, -0.49, 1.74), (0.13, 0.04, 0.42), rojo, (-6, 0, 12))
	p.caja((0.13, -0.47, 1.47), (0.16, 0.04, 0.16), rojo, (-10, 45, 12))
	# Gafeta de empleado colgando de una cinta.
	p.caja((-0.22, -0.44, 1.75), (0.04, 0.03, 0.42), cinta, (-8, 0, -10))
	p.caja((-0.27, -0.47, 1.5), (0.22, 0.03, 0.28), blanco, (-8, 0, -6))
	p.caja((-0.27, -0.49, 1.53), (0.1, 0.02, 0.1), sangre)
	# Manchas de sangre en la camisa.
	p.esfera((0.27, -0.42, 1.86), 0.16, sangre, (1.3, 0.25, 0.9))
	p.esfera((0.12, -0.43, 1.98), 0.07, sangre, (1, 0.3, 1.4))
	p.esfera((-0.12, -0.41, 1.33), 0.13, sangre, (1.4, 0.25, 0.8))
	p.unir()
	p = Pieza(cuerpo, "Head")
	# Boca abierta con dientes: hambre.
	p.caja((0.0, -0.54, 2.32), (0.34, 0.05, 0.13), sangre, (0, 0, -5))
	for i, x in enumerate((-0.12, -0.04, 0.04, 0.12)):
		p.caja((x, -0.57, 2.37 - 0.02 * (i % 2)), (0.05, 0.03, 0.06), blanco)
	p.caja((0.03, -0.57, 2.27), (0.05, 0.03, 0.05), blanco)
	# Sangre que le cae de la boca.
	p.caja((0.1, -0.56, 2.2), (0.05, 0.02, 0.14), sangre)
	p.unir()

	# Postura: encorvado, cabeza caída a un lado, brazos que buscan delante.
	def encorvar(acc, inclinacion, cabeza, brazos, oscilar=0.0, periodo=30.0):
		girar(acc, arm, "Torso", X, inclinacion, densidad=12)
		girar(acc, arm, "Neck", Y, cabeza, extra=lambda f: oscilar * onda(periodo)(f), densidad=12)
		girar(acc, arm, "Head", X, -inclinacion * 0.6, densidad=12)
		if brazos:
			girar(acc, arm, "UpperArm.R", Z, brazos, extra=lambda f: 6 * onda(periodo)(f), densidad=12)
			girar(acc, arm, "UpperArm.L", Z, -brazos * 0.8, extra=lambda f: 6 * onda(periodo, 0.5)(f), densidad=12)

	a = copiar("Idle", "idle")
	encorvar(a, 18, 16, 25, 4, 100)
	mover(a, arm, "Body", lambda f: (0, 0, -0.06), densidad=8)
	a = copiar("Walk", "walk")
	estirar(a, 1.35)  # arrastra los pies
	encorvar(a, 22, 14, 70, 7, 40.5)
	a = copiar("Run", "sprint")
	encorvar(a, 30, 8, 80, 5, 21)
	# Comer: agachado, la cabeza baja y sube como si masticara.
	a = copiar("Idle", "crouch")
	mover(a, arm, "Body", lambda f: (0, -0.12, -0.55), densidad=8)
	girar(a, arm, "Torso", X, 38, densidad=20)
	girar(a, arm, "Head", X, lambda f: 18 + 14 * onda(12)(f), densidad=40)
	girar(a, arm, "UpperArm.R", Z, 55, densidad=8)
	girar(a, arm, "UpperArm.L", Z, -55, densidad=8)
	girar(a, arm, "LowerArm.R", Y, 40, densidad=8)
	girar(a, arm, "LowerArm.L", Y, -40, densidad=8)
	# Mordida: el golpe del paquete con la cabeza que se lanza hacia delante.
	a = copiar("Punch", "attack-melee-right")
	girar(a, arm, "Torso", X, lambda f: 15 + 20 * math.sin(math.pi * min(f / 18.0, 1.0)), densidad=18)
	girar(a, arm, "Head", X, lambda f: -15 * math.sin(math.pi * min(f / 18.0, 1.0)), densidad=18)
	copiar("PickUp", "pick-up")
	copiar("Death", "die")
	copiar("RecieveHit", "hit")


def piel_humana(hexa="#C9906C"):
	return (hexa, 0.7)


def oficinista(arm, cuerpo):
	recolorear(cuerpo, {
		"Skin": piel_humana("#C48A63"),
		"Black": ("#2F3540", 0.8),        # traje gris oscuro
		"Belt": ("#1E1F22", 0.6),
		"Shirt": ("#E8E6DF", 0.8),
		"Details": ("#2F6FA8", 0.6),      # corbata azul
		"Face": ("#F5F2E8", 0.5),
		"Hair": ("#4A3020", 0.9),
	})
	vidrio = material("O_gafas", "#151515", 0.3)
	gafete = material("O_gafete", "#F1EEE6", 0.7)
	cinta = material("O_cinta", "#C23B3B", 0.7)
	carpeta = material("O_carpeta", "#C9A15A", 0.8)
	papeles = material("O_papeles", "#EEEBE2", 0.9)
	p = Pieza(cuerpo, "Head")
	for x in (-0.18, 0.18):
		p.caja((x, -0.54, 2.655), (0.26, 0.03, 0.025), vidrio)
		p.caja((x, -0.54, 2.47), (0.26, 0.03, 0.025), vidrio)
		p.caja((x - 0.125, -0.54, 2.56), (0.025, 0.03, 0.2), vidrio)
		p.caja((x + 0.125, -0.54, 2.56), (0.025, 0.03, 0.2), vidrio)
	p.unir()
	p = Pieza(cuerpo, "Torso")
	p.caja((0.22, -0.44, 1.75), (0.04, 0.03, 0.42), cinta, (-8, 0, 10))
	p.caja((0.27, -0.47, 1.5), (0.22, 0.03, 0.28), gafete, (-8, 0, 6))
	p.unir()
	# Carpeta de papeles en la mano izquierda.
	p = Pieza(cuerpo, "Fist.L")
	p.caja((1.42, -0.1, 1.86), (0.08, 0.5, 0.62), carpeta)
	p.caja((1.42, -0.1, 1.86), (0.1, 0.46, 0.58), papeles)
	p.unir()

	a = copiar("Idle", "idle")
	# Nervioso: mira a un lado y al otro.
	girar(a, arm, "Head", Z, lambda f: 25 * math.sin(f / 100.0 * 2 * math.pi), densidad=24)
	girar(a, arm, "Torso", X, -4, densidad=4)
	a = copiar("Walk", "walk")
	girar(a, arm, "Head", Z, lambda f: 10 * math.sin(f / 30.0 * 2 * math.pi), densidad=12)
	copiar("Run", "sprint")
	copiar("Punch", "attack-melee-right")
	copiar("PickUp", "interact-right")
	copiar("Death", "die")
	copiar("RecieveHit", "hit")


def guardia(arm, cuerpo):
	recolorear(cuerpo, {
		"Skin": piel_humana("#8D5B3E"),
		"Main": ("#26354D", 0.8),         # uniforme azul marino
		"Black": ("#16181C", 0.7),
		"Grey": ("#4B5260", 0.8),
		"Helmet": ("#1D2A3E", 0.6),
		"Face": ("#F5F2E8", 0.5),
	})
	oro = material("G_placa", "#D9A93A", 0.35, 0.0, 0.8)
	amarillo = material("G_banda", "#E0B83A", 0.6)
	arma = material("G_arma", "#202226", 0.4, 0.0, 0.6)
	p = Pieza(cuerpo, "Torso")
	p.caja((0.24, -0.47, 1.82), (0.14, 0.04, 0.16), oro, (0, 0, 45))
	# Banda reflectiva de "SEGURIDAD" en el pecho.
	p.caja((0.0, -0.45, 1.66), (0.86, 0.03, 0.08), amarillo)
	# Radio en el hombro.
	p.caja((-0.36, -0.36, 1.9), (0.12, 0.1, 0.2), arma)
	p.unir()
	p = Pieza(cuerpo, "Head")
	p.caja((0.0, -0.6, 2.72), (0.7, 0.05, 0.09), amarillo)
	p.unir()
	# Pistola en la mano derecha, apuntando hacia delante.
	p = Pieza(cuerpo, "Fist.R")
	p.caja((-1.42, -0.2, 1.88), (0.1, 0.48, 0.14), arma)
	p.caja((-1.42, 0.0, 1.76), (0.09, 0.12, 0.2), arma, (-15, 0, 0))
	p.unir()

	a = copiar("Idle", "idle")
	girar(a, arm, "Head", Z, lambda f: 18 * math.sin(f / 100.0 * 2 * math.pi), densidad=20)
	copiar("Walk", "walk")
	copiar("Run", "sprint")
	# Disparo: apunta con la pistola (el disparo del paquete, alargado).
	a = copiar("Shoot_OneHanded", "attack-melee-right")
	estirar(a, 1.6)
	copiar("Shoot_OneHanded", "holding-right-shoot")
	copiar("PickUp", "interact-right")
	copiar("Death", "die")
	copiar("RecieveHit", "hit")


def cazador(arm, cuerpo):
	recolorear(cuerpo, {
		"Skin": piel_humana("#6E4A36"),
		"Main": ("#1E2126", 0.85),        # táctico negro
		"Black": ("#0E0F11", 0.7),
		"DarkGreen": ("#33373E", 0.85),
		"Helmet": ("#15171A", 0.5),
		"Face": ("#FF3B2F", 0.4, 4.0),     # visor rojo
	})
	negro = material("C_equipo", "#24272C", 0.6)
	rojo = material("C_visor", "#FF2A1F", 0.3, 5.0)
	luz = material("C_linterna", "#FFF1C2", 0.2, 6.0)
	metal = material("C_metal", "#3B3F46", 0.4, 0.0, 0.7)
	p = Pieza(cuerpo, "Head")
	# Visor con dos lentes rojas encendidas y máscara de gas.
	p.caja((0.0, -0.62, 2.45), (0.7, 0.12, 0.2), negro)
	p.cilindro((-0.16, -0.69, 2.45), 0.09, 0.04, rojo, (90, 0, 0))
	p.cilindro((0.16, -0.69, 2.45), 0.09, 0.04, rojo, (90, 0, 0))
	p.cilindro((0.0, -0.66, 2.24), 0.12, 0.16, metal, (90, 0, 0))
	p.unir()
	p = Pieza(cuerpo, "Torso")
	# Chaleco con bolsillos y una linterna en el hombro.
	p.caja((0.0, -0.44, 1.72), (0.78, 0.1, 0.5), negro)
	for x in (-0.24, 0.0, 0.24):
		p.caja((x, -0.51, 1.6), (0.18, 0.06, 0.18), metal)
	p.cilindro((0.36, -0.42, 2.0), 0.07, 0.24, metal, (90, 0, 0))
	p.cilindro((0.36, -0.55, 2.0), 0.065, 0.02, luz, (90, 0, 0))
	p.unir()
	# Bastón eléctrico en la mano derecha, con la punta roja.
	p = Pieza(cuerpo, "Fist.R")
	p.cilindro((-1.42, -0.35, 1.86), 0.05, 0.7, metal, (90, 0, 0))
	p.cilindro((-1.42, -0.72, 1.86), 0.06, 0.08, rojo, (90, 0, 0))
	p.unir()

	a = copiar("Idle", "idle")
	# Escanea: gira la cabeza despacio de lado a lado.
	girar(a, arm, "Head", Z, lambda f: 35 * math.sin(f / 100.0 * 2 * math.pi), densidad=24)
	girar(a, arm, "Torso", X, 8, densidad=4)
	a = copiar("Walk", "walk")
	girar(a, arm, "Torso", X, 14, densidad=8)
	mover(a, arm, "Body", lambda f: (0, 0, -0.08), densidad=8)
	a = copiar("Run", "sprint")
	girar(a, arm, "Torso", X, 18, densidad=8)
	copiar("SwordSlash", "attack-melee-right")
	copiar("PickUp", "interact-right")
	copiar("Death", "die")
	copiar("RecieveHit", "hit")


PERSONAJES = {
	"zombi": ("Zombie_Male", zombi),
	"oficinista": ("Suit_Male", oficinista),
	"guardia": ("BlueSoldier_Male", guardia),
	"cazador": ("Soldier_Male", cazador),
}

NOMBRES = {"idle", "walk", "sprint", "crouch", "attack-melee-right", "pick-up",
	"interact-right", "holding-right-shoot", "die", "hit"}

for clave, (base, armar) in PERSONAJES.items():
	if SOLO and clave not in SOLO:
		continue
	arm, cuerpo = preparar("%s/%s.blend" % (ORIGEN, base))
	armar(arm, cuerpo)
	for a in list(bpy.data.actions):
		if a.name not in NOMBRES:
			bpy.data.actions.remove(a)
	arm.animation_data.action = bpy.data.actions["idle"]
	for a in bpy.data.actions:
		a.use_fake_user = True
		if not a.use_frame_range:
			a.frame_start, a.frame_end = a.frame_range
			a.use_frame_range = True
	bpy.ops.export_scene.gltf(
		filepath="%s/%s.glb" % (DESTINO, clave),
		export_format="GLB",
		export_animations=True,
		export_animation_mode="ACTIONS",
		export_force_sampling=True,
		export_frame_step=1,
		export_yup=True,
		export_apply=False,
		export_cameras=False,
		export_lights=False,
	)
	print("listo:", clave)
