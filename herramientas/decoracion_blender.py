# Modela en Blender la decoración nueva de la oficina y la exporta a decoracion/*.glb.
# Todo se arma con cajas, cilindros y texto, con bisel para que no se vea plano.
# El frente de cada objeto mira a -Y en Blender (+Z en Godot), como los muebles
# de Kenney: así mueble.gd los coloca igual.
#
# Uso: blender -b -P herramientas/decoracion_blender.py -- <carpeta decoracion/>
import bpy, bmesh, sys, math, random
from mathutils import Vector, Matrix, Euler

DESTINO = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else sys.argv[-1]


def lineal(hexa):
	h = hexa.lstrip("#")
	c = [int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]
	return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c) + (1.0,)


MATS = {}


def mat(hexa, rug=0.8, emi=0.0, metal=0.0):
	clave = (hexa, rug, emi, metal)
	if clave in MATS:
		return MATS[clave]
	m = bpy.data.materials.new("m_%s_%d" % (hexa.strip("#"), len(MATS)))
	m.use_nodes = True
	b = m.node_tree.nodes["Principled BSDF"]
	b.inputs["Base Color"].default_value = lineal(hexa)
	b.inputs["Roughness"].default_value = rug
	b.inputs["Metallic"].default_value = metal
	if emi > 0:
		b.inputs["Emission Color"].default_value = lineal(hexa)
		b.inputs["Emission Strength"].default_value = emi
	MATS[clave] = m
	return m


def limpiar():
	bpy.ops.wm.read_factory_settings(use_empty=True)
	MATS.clear()


def objeto(bm, m, bisel=0.0):
	me = bpy.data.meshes.new("p")
	bm.to_mesh(me)
	bm.free()
	ob = bpy.data.objects.new("p", me)
	bpy.context.scene.collection.objects.link(ob)
	me.materials.append(m)
	if bisel > 0:
		mod = ob.modifiers.new("b", "BEVEL")
		mod.width = bisel
		mod.segments = 2
		mod.limit_method = "ANGLE"
	return ob


def caja(c, t, m, rot=(0, 0, 0), bisel=0.01):
	bm = bmesh.new()
	r = bmesh.ops.create_cube(bm, size=1.0)
	M = Matrix.Translation(Vector(c)) @ Euler([math.radians(a) for a in rot]).to_matrix().to_4x4() @ Matrix.Diagonal(Vector(t)).to_4x4()
	bmesh.ops.transform(bm, matrix=M, verts=r["verts"])
	return objeto(bm, m, bisel if min(t) > bisel * 3 else 0)


def cilindro(c, r1, h, m, rot=(0, 0, 0), r2=None, lados=16, bisel=0.0):
	bm = bmesh.new()
	res = bmesh.ops.create_cone(bm, cap_ends=True, segments=lados, radius1=r1, radius2=r1 if r2 is None else r2, depth=h)
	M = Matrix.Translation(Vector(c)) @ Euler([math.radians(a) for a in rot]).to_matrix().to_4x4()
	bmesh.ops.transform(bm, matrix=M, verts=res["verts"])
	ob = objeto(bm, m, bisel)
	for p in ob.data.polygons:
		p.use_smooth = True
	return ob


def texto(cuerpo, c, alto, m, rot=(90, 0, 0)):
	cu = bpy.data.curves.new("t", "FONT")
	cu.body = cuerpo
	cu.align_x = "CENTER"
	cu.align_y = "CENTER"
	cu.size = alto
	cu.extrude = 0.004
	ob = bpy.data.objects.new("t", cu)
	bpy.context.scene.collection.objects.link(ob)
	ob.location = c
	ob.rotation_euler = [math.radians(a) for a in rot]
	ob.data.materials.append(m)
	bpy.context.view_layer.objects.active = ob
	ob.select_set(True)
	bpy.ops.object.convert(target="MESH")
	return ob


def exportar(nombre):
	bpy.ops.object.select_all(action="SELECT")
	objs = bpy.context.selected_objects
	for o in objs:
		bpy.context.view_layer.objects.active = o
		for mod in list(o.modifiers):
			bpy.ops.object.modifier_apply(modifier=mod.name)
	bpy.context.view_layer.objects.active = objs[0]
	bpy.ops.object.join()
	bpy.context.active_object.name = nombre
	bpy.ops.export_scene.gltf(filepath="%s/%s.glb" % (DESTINO, nombre), export_format="GLB",
		export_yup=True, export_apply=True, export_animations=False)
	print("listo:", nombre)


# ---------------------------------------------------------------- objetos

def dispensador_agua():
	blanco = mat("#D8D6CF", 0.6)
	caja((0, 0, 0.5), (0.4, 0.4, 1.0), blanco)
	caja((0, -0.205, 0.62), (0.3, 0.02, 0.18), mat("#3A3D42", 0.5))
	cilindro((-0.06, -0.24, 0.72), 0.025, 0.06, mat("#B3302B", 0.4), (90, 0, 0))
	cilindro((0.06, -0.24, 0.72), 0.025, 0.06, mat("#2F62A8", 0.4), (90, 0, 0))
	cilindro((0, 0, 1.24), 0.16, 0.46, mat("#7FB5D9", 0.15), r2=0.15)
	cilindro((0, 0, 1.49), 0.06, 0.05, mat("#2F62A8", 0.4))


def archivador():
	cuerpo = mat("#5D6B66", 0.55, metal=0.4)
	frente = mat("#6E7D77", 0.5, metal=0.4)
	asa = mat("#C9CCD1", 0.3, metal=0.9)
	caja((0, 0, 0.65), (0.5, 0.62, 1.3), cuerpo)
	for i in range(4):
		z = 0.18 + i * 0.31
		sale = 0.28 if i == 2 else 0.0
		caja((0, -0.32 - sale, z), (0.46, 0.03, 0.27), frente)
		caja((0, -0.345 - sale, z + 0.06), (0.14, 0.02, 0.025), asa)
		if sale:
			caja((0, -0.17 - sale / 2, z - 0.02), (0.42, sale + 0.02, 0.2), cuerpo, bisel=0)
			for k in range(5):
				caja((0, -0.32 + k * 0.05 - sale * 0.4, z + 0.1), (0.38, 0.004, 0.24), mat("#EEEBE2", 0.9), (random.uniform(-8, 8), 0, 0), bisel=0)


def maquina_expendedora():
	random.seed(4)
	caja((0, 0, 0.95), (1.0, 0.8, 1.9), mat("#7A1E22", 0.5))
	caja((-0.12, -0.41, 1.15), (0.66, 0.03, 1.3), mat("#A8E0D2", 0.1, 1.2))
	colores = ["#E0B83A", "#D9583B", "#3A9AD9", "#6BBF59", "#E8E6DF", "#9B59B6"]
	for fila in range(5):
		for col in range(4):
			caja((-0.38 + col * 0.17, -0.44, 0.62 + fila * 0.24), (0.1, 0.05, 0.13), mat(random.choice(colores), 0.5), bisel=0)
	caja((0.33, -0.41, 1.25), (0.22, 0.03, 0.5), mat("#1C1D20", 0.4))
	for i in range(6):
		caja((0.28 + (i % 3) * 0.05, -0.43, 1.35 - (i // 3) * 0.06), (0.035, 0.02, 0.035), mat("#3EE07A", 0.3, 3.0), bisel=0)
	caja((0, -0.41, 0.25), (0.6, 0.03, 0.16), mat("#111214", 0.3))
	caja((0, 0, 1.92), (1.02, 0.82, 0.06), mat("#5A1418", 0.5))


def pizarra():
	random.seed(7)
	caja((0, 0, 0.55), (1.8, 0.05, 1.1), mat("#DCDCD2", 0.25))
	marco = mat("#9EA3A8", 0.3, metal=0.8)
	caja((0, 0, 1.11), (1.84, 0.07, 0.03), marco)
	caja((0, 0, -0.01), (1.84, 0.07, 0.03), marco)
	caja((-0.91, 0, 0.55), (0.03, 0.07, 1.14), marco)
	caja((0.91, 0, 0.55), (0.03, 0.07, 1.14), marco)
	caja((0, -0.06, 0.02), (0.8, 0.08, 0.03), marco)
	rojo = mat("#B3221E", 0.4)
	azul = mat("#24418C", 0.4)
	for i in range(9):
		y = 0.95 - i * 0.09
		caja((-0.45 + random.uniform(-0.05, 0.05), -0.03, y), (random.uniform(0.3, 0.7), 0.005, 0.015), azul, bisel=0)
	texto("AYUDA", (0.38, -0.035, 0.5), 0.2, rojo, (90, 0, -4))
	for i in range(6):
		caja((0.3 + random.uniform(-0.3, 0.3), -0.03, 0.25 + random.uniform(0, 0.2)), (0.02, 0.005, random.uniform(0.1, 0.3)), rojo, (0, random.uniform(-20, 20), 0), bisel=0)


def cuadro(nombre, estilo):
	random.seed(hash(nombre) % 100)
	marco = mat("#3B2A1E", 0.6)
	caja((0, 0, 0.33), (0.92, 0.05, 0.66), marco)
	if estilo == "abstracto":
		caja((0, -0.03, 0.33), (0.8, 0.01, 0.54), mat("#2E5E5A", 0.8), bisel=0)
		caja((-0.15, -0.036, 0.4), (0.35, 0.01, 0.3), mat("#D9783B", 0.8), bisel=0)
		caja((0.2, -0.04, 0.25), (0.25, 0.01, 0.2), mat("#E0C25A", 0.8), bisel=0)
	elif estilo == "paisaje":
		caja((0, -0.03, 0.42), (0.8, 0.01, 0.36), mat("#5E7C99", 0.8), bisel=0)
		caja((0, -0.032, 0.2), (0.8, 0.01, 0.1), mat("#4E6B3A", 0.8), bisel=0)
		cilindro((0.2, -0.04, 0.47), 0.07, 0.01, mat("#F0D98A", 0.5, 0.5), (90, 0, 0))
	else:  # retrato del empleado del mes, con los ojos tachados
		caja((0, -0.03, 0.33), (0.8, 0.01, 0.54), mat("#6E6253", 0.8), bisel=0)
		cilindro((0, -0.04, 0.4), 0.13, 0.01, mat("#C9A27E", 0.8), (90, 0, 0))
		caja((0, -0.045, 0.16), (0.4, 0.01, 0.2), mat("#2F3540", 0.8), bisel=0)
		for x in (-0.05, 0.05):
			caja((x, -0.05, 0.42), (0.06, 0.005, 0.015), mat("#8E1B1B", 0.4), (0, 45, 0), bisel=0)
			caja((x, -0.05, 0.42), (0.06, 0.005, 0.015), mat("#8E1B1B", 0.4), (0, -45, 0), bisel=0)
		texto("EMPLEADO DEL MES", (0, -0.05, 0.03), 0.04, mat("#E0C25A", 0.5))


def extintor():
	caja((0, 0.02, 1.0), (0.3, 0.02, 0.3), mat("#B3221E", 0.5))
	texto("FUEGO", (0, 0.005, 1.0), 0.07, mat("#F2F0EA", 0.5))
	caja((0, 0.0, 0.42), (0.16, 0.04, 0.05), mat("#2B2C2F", 0.4))
	cilindro((0, -0.08, 0.32), 0.09, 0.5, mat("#C42A22", 0.35))
	cilindro((0, -0.08, 0.6), 0.03, 0.08, mat("#2B2C2F", 0.4))
	caja((0.05, -0.12, 0.62), (0.1, 0.02, 0.02), mat("#2B2C2F", 0.4))
	cilindro((0.08, -0.15, 0.45), 0.015, 0.3, mat("#111111", 0.6))


def letrero_salida():
	caja((0, 0, 0.13), (0.72, 0.08, 0.26), mat("#1F9E5A", 0.4, 2.5))
	texto("SALIDA", (0.06, -0.045, 0.13), 0.13, mat("#F4FFF6", 0.3, 4.0))
	caja((-0.26, -0.045, 0.13), (0.1, 0.01, 0.12), mat("#F4FFF6", 0.3, 4.0), bisel=0)


def servidor():
	random.seed(11)
	caja((0, 0, 1.0), (0.7, 0.95, 2.0), mat("#17191C", 0.45, metal=0.3))
	for i in range(14):
		z = 0.2 + i * 0.125
		caja((0, -0.48, z), (0.62, 0.02, 0.1), mat("#24272C", 0.4, metal=0.4), bisel=0)
		for k in range(5):
			if random.random() < 0.7:
				c = random.choice(["#2EE07A", "#2EE07A", "#3A8CFF", "#FFB43A", "#FF3B2F"])
				caja((-0.25 + k * 0.04, -0.495, z), (0.02, 0.01, 0.02), mat(c, 0.3, 4.0), bisel=0)
		caja((0.15, -0.495, z), (0.22, 0.01, 0.05), mat("#0E0F11", 0.5), bisel=0)


def fotocopiadora():
	caja((0, 0, 0.45), (0.95, 0.68, 0.9), mat("#BFC1C0", 0.55))
	caja((0, 0.02, 0.93), (0.9, 0.6, 0.06), mat("#5A5D63", 0.5))
	caja((0.3, -0.3, 0.92), (0.25, 0.1, 0.03), mat("#2B2C2F", 0.4))
	caja((0.24, -0.35, 0.94), (0.04, 0.01, 0.02), mat("#3EE07A", 0.3, 3.0), bisel=0)
	caja((-0.55, 0, 0.62), (0.2, 0.4, 0.02), mat("#EEEBE2", 0.9), (0, -8, 0))
	for i in range(3):
		caja((0, -0.345, 0.2 + i * 0.2), (0.85, 0.01, 0.16), mat("#A8AAA9", 0.55), bisel=0)


def reloj():
	cilindro((0, 0, 0.2), 0.2, 0.05, mat("#1C1D20", 0.5), (90, 0, 0), lados=24)
	cilindro((0, -0.027, 0.2), 0.18, 0.01, mat("#ECE8DE", 0.6), (90, 0, 0), lados=24)
	caja((0.04, -0.035, 0.24), (0.015, 0.005, 0.12), mat("#111111", 0.5), (0, -30, 0), bisel=0)
	caja((-0.05, -0.035, 0.2), (0.11, 0.005, 0.012), mat("#111111", 0.5), (0, 0, 0), bisel=0)
	caja((0.0, -0.036, 0.16), (0.005, 0.005, 0.13), mat("#B3221E", 0.5), (0, 160, 0), bisel=0)


def planta_muerta():
	random.seed(5)
	cilindro((0, 0, 0.22), 0.26, 0.44, mat("#8A4E32", 0.8), r2=0.2)
	cilindro((0, 0, 0.43), 0.24, 0.04, mat("#3A2A1E", 0.9))
	hoja = mat("#6B5A33", 0.9)
	seca = mat("#4A3B22", 0.9)
	for i in range(11):
		a = i / 11 * 360 + random.uniform(-15, 15)
		cae = random.uniform(25, 70)
		largo = random.uniform(0.5, 0.85)
		d = Vector((math.cos(math.radians(a)), math.sin(math.radians(a)), 0))
		c = Vector((0, 0, 0.45)) + d * (largo * 0.35) + Vector((0, 0, largo * 0.3))
		caja(c, (0.07, 0.02, largo), random.choice([hoja, seca]), (cae * d.y, -cae * d.x, 0), bisel=0)


def papeles():
	random.seed(9)
	blanco = mat("#E9E6DD", 0.9)
	sucio = mat("#C9C2AE", 0.9)
	for i in range(9):
		caja((random.uniform(-0.6, 0.6), random.uniform(-0.5, 0.5), 0.003 + i * 0.002), (0.21, 0.3, 0.003),
			random.choice([blanco, blanco, sucio]), (0, 0, random.uniform(0, 180)), bisel=0)


def casilleros():
	cuerpo = mat("#4A5A6A", 0.5, metal=0.4)
	puerta = mat("#56687A", 0.45, metal=0.4)
	oscuro = mat("#1E2328", 0.6)
	caja((0, 0, 0.95), (1.2, 0.5, 1.9), cuerpo)
	for i in range(3):
		x = -0.4 + i * 0.4
		if i == 1:  # entreabierto
			caja((x - 0.12, -0.38, 0.95), (0.03, 0.36, 1.8), puerta, (0, 0, 35))
			caja((x, -0.24, 0.95), (0.36, 0.02, 1.8), oscuro, bisel=0)
		else:
			caja((x, -0.26, 0.95), (0.37, 0.03, 1.8), puerta)
			for k in range(4):
				caja((x, -0.28, 1.6 - k * 0.05), (0.2, 0.01, 0.015), oscuro, bisel=0)
			caja((x + 0.13, -0.29, 0.95), (0.02, 0.02, 0.1), mat("#C9CCD1", 0.3, metal=0.9), bisel=0)


def tablero_corcho():
	random.seed(3)
	caja((0, 0, 0.4), (1.2, 0.04, 0.8), mat("#A0764A", 0.95))
	marco = mat("#4A3527", 0.6)
	for c, t in (((0, 0, 0.81), (1.24, 0.05, 0.03)), ((0, 0, -0.01), (1.24, 0.05, 0.03)),
			((-0.61, 0, 0.4), (0.03, 0.05, 0.84)), ((0.61, 0, 0.4), (0.03, 0.05, 0.84))):
		caja(c, t, marco, bisel=0)
	for i in range(8):
		color = random.choice(["#EEEBE2", "#F2E27A", "#EEEBE2", "#F7B3B3", "#BFE3F2"])
		x, z = random.uniform(-0.45, 0.45), random.uniform(0.15, 0.65)
		caja((x, -0.025, z), (random.uniform(0.12, 0.22), 0.004, random.uniform(0.12, 0.2)), mat(color, 0.9), (0, random.uniform(-12, 12), 0), bisel=0)
		cilindro((x, -0.03, z + 0.07), 0.012, 0.01, mat("#C42A22", 0.4), (90, 0, 0), lados=8)


def cocineta():
	madera = mat("#6B5440", 0.6)
	caja((0, 0, 0.42), (2.0, 0.6, 0.84), mat("#8C8F8A", 0.6))
	caja((0, 0, 0.87), (2.04, 0.64, 0.05), madera)
	for i in range(4):
		caja((-0.75 + i * 0.5, -0.305, 0.42), (0.46, 0.02, 0.76), mat("#9EA19C", 0.5))
	caja((-0.5, 0.02, 1.06), (0.5, 0.36, 0.32), mat("#1C1D20", 0.4))
	caja((-0.55, -0.165, 1.06), (0.3, 0.01, 0.2), mat("#2A3A2E", 0.2, 0.4), bisel=0)
	caja((0.35, 0.05, 1.05), (0.24, 0.25, 0.32), mat("#2B2C2F", 0.4))
	cilindro((0.35, -0.04, 0.98), 0.07, 0.14, mat("#3A2416", 0.2))
	cilindro((0.75, -0.05, 0.95), 0.045, 0.1, mat("#D9D4C7", 0.5))
	cilindro((0.85, 0.05, 0.95), 0.045, 0.1, mat("#C23B3B", 0.5))


def bolsa_cadaver():
	b = cilindro((0, 0, 0.16), 0.3, 1.8, mat("#1B1D1F", 0.35), (0, 90, 0), lados=12)
	b.scale = (1, 1, 0.55)
	caja((0, -0.0, 0.33), (1.6, 0.03, 0.02), mat("#8A8D91", 0.3, metal=0.8), bisel=0)
	caja((0.85, 0, 0.0), (0.4, 0.5, 0.003), mat("#5C0B0B", 0.3), bisel=0)


OBJETOS = {
	"dispensador_agua": dispensador_agua, "archivador": archivador,
	"maquina_expendedora": maquina_expendedora, "pizarra": pizarra,
	"cuadro_abstracto": lambda: cuadro("a", "abstracto"), "cuadro_paisaje": lambda: cuadro("b", "paisaje"),
	"cuadro_empleado": lambda: cuadro("c", "empleado"), "extintor": extintor,
	"letrero_salida": letrero_salida, "servidor": servidor, "fotocopiadora": fotocopiadora,
	"reloj": reloj, "planta_muerta": planta_muerta, "papeles": papeles, "casilleros": casilleros,
	"tablero_corcho": tablero_corcho, "cocineta": cocineta, "bolsa_cadaver": bolsa_cadaver,
}

for nombre, hacer in OBJETOS.items():
	limpiar()
	random.seed(1)
	hacer()
	exportar(nombre)
