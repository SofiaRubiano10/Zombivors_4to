# Genera los 5 pisos del edificio: pisos/piso_1.tscn ... pisos/piso_5.tscn.
#
# Cada piso es una escena aparte que se puede abrir y editar en Godot (mover
# muebles, paredes, lámparas o los puntos de comida, salida, trampas y rutas).
# Este script solo sirve para armarlos la primera vez o rehacerlos desde cero:
# si ya se editó un piso a mano, volver a correrlo borra esos cambios.
#
# Los pisos crecen: el 1 es una oficina chica de 4 salas y el 5 un piso entero
# de 16 salas con tres pasillos. El piso 3 es el mapa original del juego (el de
# main.tscn hasta ahora) con sus muebles en el mismo lugar, más la decoración nueva.
#
# Uso: python3 herramientas/generar_pisos.py
import math, random, re, os, json

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ALTO_MURO = 2.6
GROSOR = 0.5

# ------------------------------------------------------------------ catálogo
# nombre: (ruta, (ancho x, alto y, fondo z) ya escalado, escala, sólido, repintar)
K = "res://muebles/%s.glb"
D = "res://decoracion/%s.glb"
KENNEY = {"bookcaseClosed": [0.4, 0.85, 0.25], "bookcaseClosedWide": [0.8, 0.79, 0.25], "bookcaseOpen": [0.4, 0.88, 0.25],
	"cardboardBoxClosed": [0.212, 0.281, 0.212], "cardboardBoxOpen": [0.372, 0.281, 0.212], "chair": [0.2, 0.47, 0.2],
	"chairDesk": [0.335, 0.608, 0.314], "coatRackStanding": [0.273, 0.77, 0.273], "computerKeyboard": [0.282, 0.028, 0.118],
	"computerScreen": [0.393, 0.294, 0.104], "desk": [0.734, 0.384, 0.392], "deskCorner": [0.974, 0.384, 0.974],
	"loungeSofa": [0.98, 0.46, 0.41], "plantSmall1": [0.095, 0.14, 0.095], "pottedPlant": [0.212, 0.654, 0.241],
	"table": [0.841, 0.327, 0.447], "tableCoffee": [0.661, 0.23, 0.4], "trashcan": [0.208, 0.428, 0.234]}
PROPIOS = {"archivador": [0.5, 1.3, 0.94], "bolsa_cadaver": [1.95, 0.42, 0.6], "casilleros": [1.2, 1.9, 0.79],
	"cocineta": [2.04, 1.22, 0.64], "cuadro_abstracto": [0.92, 0.66, 0.07], "cuadro_empleado": [0.92, 0.66, 0.08],
	"cuadro_paisaje": [0.92, 0.66, 0.07], "dispensador_agua": [0.4, 1.51, 0.47], "extintor": [0.3, 1.08, 0.2],
	"fotocopiadora": [1.13, 0.96, 0.69], "letrero_salida": [0.72, 0.26, 0.09], "maquina_expendedora": [1.02, 1.95, 0.88],
	"papeles": [1.2, 0.02, 1.1], "pizarra": [1.85, 1.15, 0.13], "planta_muerta": [1.1, 1.07, 0.96], "reloj": [0.4, 0.4, 0.06],
	"servidor": [0.7, 2.0, 0.98], "tablero_corcho": [1.25, 0.85, 0.06]}
CATALOGO = {}
for n, t in KENNEY.items():
	CATALOGO[n] = (K % n, [t[0] * 2, t[1] * 2, t[2] * 2], 2.0, True, True)
for n, t in PROPIOS.items():
	CATALOGO[n] = (D % n, t, 1.0, True, False)
NO_SOLIDOS = {"computerKeyboard", "computerScreen", "chairDesk", "chair", "plantSmall1", "papeles", "bolsa_cadaver",
	"cuadro_abstracto", "cuadro_empleado", "cuadro_paisaje", "extintor", "letrero_salida", "pizarra", "reloj", "tablero_corcho"}
EN_MURO = {"cuadro_abstracto", "cuadro_empleado", "cuadro_paisaje", "extintor", "letrero_salida", "pizarra", "reloj", "tablero_corcho"}

# Aspecto de cada tipo de sala: suelo (textura, color), luz (color, cuántas dañadas
# o fundidas de cada 10) y qué tan oscura es (la lee la visión del zombi).
TIPOS = {
	"recepcion": ("madera", "#6B4A35", "#FFD9A0", 3, 0.35),
	"oficina": ("alfombra", "#3D5555", "#C8D8FF", 5, 0.5),
	"abierta": ("alfombra", "#45506A", "#C8D8FF", 5, 0.6),
	"juntas": ("alfombra", "#5C3539", "#FFC98A", 6, 0.7),
	"gerencia": ("madera", "#4E3526", "#FFC07A", 4, 0.35),
	"archivo": ("baldosa", "#7A7466", "#CFEFC8", 7, 1.0),
	"cocina": ("baldosa", "#8C8A7E", "#E8F0FF", 5, 0.5),
	"servidores": ("baldosa", "#2F3742", "#6FA8FF", 6, 1.0),
	"copias": ("baldosa", "#6E6A62", "#D8E4FF", 6, 0.7),
	"casilleros": ("baldosa", "#4E6A68", "#C9F0D9", 7, 0.8),
	"pasillo": ("baldosa", "#5C5A52", "#D0DCF5", 6, 0.7),
}
# Color de las paredes: cada piso un poco más enfermo que el anterior.
MUROS = {1: "#7D7A68", 2: "#6B7566", 3: "#66707A", 4: "#735F5A", 5: "#5A5155"}


def color_godot(hexa, a=1.0):
	h = hexa.lstrip("#")
	r, g, b = (int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))
	return "Color(%.3f, %.3f, %.3f, %g)" % (r, g, b, a)


def rot_y(g):
	r = math.radians(g)
	c, s = math.cos(r), math.sin(r)
	c = 0.0 if abs(c) < 1e-9 else c
	s = 0.0 if abs(s) < 1e-9 else s
	return [[c, 0, s], [0, 1, 0], [-s, 0, c]]


def transform(pos, g=0.0, basis=None):
	b = basis or rot_y(g)
	v = [b[0][0], b[0][1], b[0][2], b[1][0], b[1][1], b[1][2], b[2][0], b[2][1], b[2][2], pos[0], pos[1], pos[2]]
	return "Transform3D(%s)" % ", ".join(fmt(x) for x in v)


def fmt(x):
	x = round(x, 4)
	if x == int(x):
		return str(int(x))
	return ("%.4f" % x).rstrip("0").rstrip(".")


# ------------------------------------------------------------------ escena

class Escena:
	"""Arma el texto de un .tscn: recursos externos, sub-recursos y nodos."""

	def __init__(self):
		self.ext = {}
		self.sub = []
		self.sub_ids = {}
		self.nodos = []

	def ext_res(self, tipo, ruta):
		if ruta not in self.ext:
			self.ext[ruta] = (tipo, "e%d" % (len(self.ext) + 1))
		return 'ExtResource("%s")' % self.ext[ruta][1]

	def sub_res(self, tipo, clave, props):
		if clave not in self.sub_ids:
			ident = "%s_%d" % (tipo, len(self.sub) + 1)
			self.sub_ids[clave] = ident
			self.sub.append((tipo, ident, props))
		return 'SubResource("%s")' % self.sub_ids[clave]

	def nodo(self, nombre, tipo, padre, props=None, instancia=None):
		self.nodos.append((nombre, tipo, padre, props or [], instancia))

	def texto(self):
		out = ["[gd_scene format=3]", ""]
		for ruta, (tipo, ident) in self.ext.items():
			out.append('[ext_resource type="%s" path="%s" id="%s"]' % (tipo, ruta, ident))
		out.append("")
		for tipo, ident, props in self.sub:
			out.append('[sub_resource type="%s" id="%s"]' % (tipo, ident))
			out += ["%s = %s" % p for p in props]
			out.append("")
		for nombre, tipo, padre, props, instancia in self.nodos:
			cab = '[node name="%s"' % nombre
			if tipo:
				cab += ' type="%s"' % tipo
			if padre is not None:
				cab += ' parent="%s"' % padre
			if instancia:
				cab += " instance=%s" % instancia
			out.append(cab + "]")
			out += ["%s = %s" % p for p in props]
			out.append("")
		return "\n".join(out)


# ------------------------------------------------------------------ plano

class Sala:
	def __init__(self, nombre, tipo, rects):
		self.nombre = nombre
		self.tipo = tipo
		self.rects = rects  # (x0, z0, x1, z1)
		self.libre = None   # celdas de 0.5 m: True libre

	def area(self):
		return sum((r[2] - r[0]) * (r[3] - r[1]) for r in self.rects)

	def contiene(self, x, z, margen=0.0):
		return any(r[0] + margen <= x <= r[2] - margen and r[1] + margen <= z <= r[3] - margen for r in self.rects)

	def centro(self):
		r = max(self.rects, key=lambda r: (r[2] - r[0]) * (r[3] - r[1]))
		return ((r[0] + r[2]) / 2, (r[1] + r[3]) / 2)


class Plano:
	def __init__(self, numero, ancho, fondo, semilla):
		self.n = numero
		self.x0, self.x1 = -ancho // 2, ancho // 2
		self.z0, self.z1 = -fondo // 2, fondo // 2
		self.salas = []
		self.puertas = []   # (x, z, "h"|"v", ancho)
		self.mamparas = []  # muros sueltos (x0, z0, x1, z1)
		self.inicio = None
		self.rng = random.Random(semilla)
		self.muebles = []   # (sala, nombre, pos, giro, extra_props)
		self.ocupado = []   # rectángulos (x0, z0, x1, z1) de lo sólido
		self.calcos = []    # (textura, pos, giro, tam, en_muro)
		self.lamparas = []  # (pos, estado, energia, color)

	def sala(self, nombre, tipo, *rects):
		s = Sala(nombre, tipo, list(rects))
		self.salas.append(s)
		return s

	def puerta(self, x, z, o, ancho=2):
		self.puertas.append((x, z, o, ancho))

	def sala_en(self, x, z):
		for s in self.salas:
			if s.contiene(x, z):
				return s
		return None

	# --- muros: una rejilla de 1 m con la sala de cada celda; hay muro donde cambia.
	def muros(self):
		ids = {}
		for i, s in enumerate(self.salas):
			for r in s.rects:
				for x in range(r[0], r[2]):
					for z in range(r[1], r[3]):
						ids[(x, z)] = i
		huecos = set()
		for x, z, o, a in self.puertas:
			for k in range(-a // 2, a // 2):
				if o == "h":
					huecos.add(("h", x + k, z))
				else:
					huecos.add(("v", x, z + k))
		tramos = []
		for z in range(self.z0, self.z1 + 1):
			corrida = None
			for x in range(self.x0, self.x1 + 1):
				muro = x < self.x1 and ids.get((x, z - 1)) != ids.get((x, z)) and ("h", x, z) not in huecos
				if muro and corrida is None:
					corrida = x
				if not muro and corrida is not None:
					tramos.append(("h", corrida, z, x, z))
					corrida = None
		for x in range(self.x0, self.x1 + 1):
			corrida = None
			for z in range(self.z0, self.z1 + 1):
				muro = z < self.z1 and ids.get((x - 1, z)) != ids.get((x, z)) and ("v", x, z) not in huecos
				if muro and corrida is None:
					corrida = z
				if not muro and corrida is not None:
					tramos.append(("v", x, corrida, x, z))
					corrida = None
		for m in self.mamparas:
			tramos.append(("h" if m[1] == m[3] else "v",) + tuple(m))
		return tramos

	# --- ocupación
	def libre(self, x0, z0, x1, z1, margen=0.0):
		for o in self.ocupado:
			if x0 - margen < o[2] and x1 + margen > o[0] and z0 - margen < o[3] and z1 + margen > o[1]:
				return False
		return True

	def cerca_de_puerta(self, x, z, dist=1.8):
		for px, pz, o, a in self.puertas:
			if abs(x - px) < a / 2 + dist and abs(z - pz) < a / 2 + dist:
				return True
		return False

	def poner(self, sala, nombre, pos, giro=0.0, alto=0.0, extra=None, ocupar=None, forzar=False):
		"""Pone un mueble si cabe. pos es el centro en el suelo. Devuelve True si entró."""
		ruta, tam, esc, solido, rep = CATALOGO[nombre]
		w, d = (tam[0], tam[2]) if round(giro) % 180 == 0 else (tam[2], tam[0])
		x, z = pos
		caja = (x - w / 2, z - d / 2, x + w / 2, z + d / 2)
		es_solido = nombre not in NO_SOLIDOS
		if not forzar and nombre not in EN_MURO:
			if not sala.contiene(caja[0], caja[1], -0.01) or not sala.contiene(caja[2], caja[3], -0.01):
				return False
			if es_solido and (not self.libre(*caja, margen=0.05) or self.cerca_de_puerta(x, z, 1.2 + max(w, d) / 2)):
				return False
		if es_solido or ocupar:
			self.ocupado.append(ocupar or caja)
		self.muebles.append((sala, nombre, (x, alto, z), giro, extra or {}))
		return True

	def contra_muro(self, sala, nombre, lado, t, alto=0.0, rect=None, separar=0.02, **kw):
		"""Pone algo con la espalda en un muro de la sala. lado N/S/E/O; t de 0 a 1 a lo largo."""
		r = rect or max(sala.rects, key=lambda r: (r[2] - r[0]) * (r[3] - r[1]))
		tam = CATALOGO[nombre][1]
		fondo = tam[2] / 2 + GROSOR / 2 + separar
		if lado == "N":
			pos, giro = (r[0] + (r[2] - r[0]) * t, r[1] + fondo), 0
		elif lado == "S":
			pos, giro = (r[0] + (r[2] - r[0]) * t, r[3] - fondo), 180
		elif lado == "O":
			pos, giro = (r[0] + fondo, r[1] + (r[3] - r[1]) * t), 90
		else:
			pos, giro = (r[2] - fondo, r[1] + (r[3] - r[1]) * t), 270
		if nombre in EN_MURO and self.cerca_de_puerta(pos[0], pos[1], 0.6 + tam[0] / 2):
			return False
		return self.poner(sala, nombre, pos, giro, alto, **kw)

	def escritorio(self, sala, pos, giro, roto=False):
		"""Escritorio con pantalla, teclado y silla. La silla queda del lado +z local."""
		b = rot_y(giro)

		def off(dx, dz):
			return (pos[0] + b[0][0] * dx + b[0][2] * dz, pos[1] + b[2][0] * dx + b[2][2] * dz)
		if not self.poner(sala, "desk", pos, giro):
			return False
		self.poner(sala, "computerScreen", off(0, -0.2), giro, 0.76)
		self.poner(sala, "computerKeyboard", off(0, 0.25), giro, 0.76)
		r = self.rng
		if roto and r.random() < 0.5:
			# Silla volcada: tirada de lado junto al escritorio.
			c = off(r.uniform(-0.4, 0.4), 1.05)
			self.muebles.append((sala, "chairDesk", (c[0], 0.3, c[1]), 0, {"basis": volcada(r.uniform(0, 360))}))
		else:
			self.poner(sala, "chairDesk", off(r.uniform(-0.1, 0.1), 0.95), giro + 180 + r.uniform(-25, 25))
		return True

	def punto_libre(self, sala, margen_muro=1.2, margen_mueble=0.9, evitar=(), dist_min=0.0, intentos=300, rect=None):
		r = self.rng
		for _ in range(intentos):
			rr = rect or r.choice(sala.rects)
			if rr[2] - rr[0] < margen_muro * 2 + 0.2 or rr[3] - rr[1] < margen_muro * 2 + 0.2:
				continue
			x = round(r.uniform(rr[0] + margen_muro, rr[2] - margen_muro) * 2) / 2
			z = round(r.uniform(rr[1] + margen_muro, rr[3] - margen_muro) * 2) / 2
			if not self.libre(x - 0.1, z - 0.1, x + 0.1, z + 0.1, margen_mueble):
				continue
			if any(math.hypot(x - e[0], z - e[1]) < dist_min for e in evitar):
				continue
			return (x, z)
		return None


def volcada(giro):
	# Tumbada de costado (90° sobre z) y girada al azar sobre el suelo.
	a = math.radians(giro)
	ry = [[math.cos(a), 0, math.sin(a)], [0, 1, 0], [-math.sin(a), 0, math.cos(a)]]
	rz = [[0, -1, 0], [1, 0, 0], [0, 0, 1]]
	return [[sum(ry[i][k] * rz[k][j] for k in range(3)) for j in range(3)] for i in range(3)]


# ------------------------------------------------------------------ amueblado por tipo

def amueblar(p, s):
	r = p.rng
	rect = max(s.rects, key=lambda q: (q[2] - q[0]) * (q[3] - q[1]))
	ancho, fondo = rect[2] - rect[0], rect[3] - rect[1]
	t = s.tipo
	if t == "recepcion":
		p.poner(s, "deskCorner", (rect[0] + 2.0, rect[1] + 2.0), 0)
		p.poner(s, "computerScreen", (rect[0] + 1.6, rect[1] + 1.5), 0, 0.76)
		p.poner(s, "chairDesk", (rect[0] + 2.2, rect[1] + 2.6), 200)
		p.contra_muro(s, "loungeSofa", "S", 0.35)
		p.contra_muro(s, "loungeSofa", "S", 0.7)
		p.poner(s, "tableCoffee", (rect[0] + ancho * 0.52, rect[3] - 2.4), 0)
		p.contra_muro(s, "pottedPlant", "E", 0.15)
		p.contra_muro(s, "dispensador_agua", "E", 0.5)
		p.contra_muro(s, "coatRackStanding", "O", 0.85)
		p.contra_muro(s, "cuadro_paisaje", "S", 0.5, 1.4)
		p.contra_muro(s, "reloj", "N", 0.6, 1.8)
	elif t in ("oficina", "abierta"):
		filas = 1 if fondo < 9 else 2
		cols = max(1, int((ancho - 3) / 3.0))
		for f in range(filas):
			z = rect[1] + 1.2 + f * 4.2
			for c in range(cols):
				x = rect[0] + 2.2 + c * 3.0
				p.escritorio(s, (x, z), 0, roto=True)
				if t == "abierta" and z + 2.6 < rect[3] - 1.5:
					p.escritorio(s, (x, z + 2.5), 180, roto=True)
		p.contra_muro(s, "bookcaseClosedWide", "S", 0.2)
		p.contra_muro(s, "bookcaseOpen", "S", 0.4)
		p.contra_muro(s, "archivador", "S", 0.8)
		p.contra_muro(s, "pottedPlant", "S", 0.95)
		p.contra_muro(s, "trashcan", "E", 0.4)
		p.contra_muro(s, r.choice(["cuadro_abstracto", "tablero_corcho"]), "O", 0.5, 1.3)
		p.contra_muro(s, "reloj", "N", 0.5, 2.0)
		if t == "abierta":
			p.contra_muro(s, "fotocopiadora", "E", 0.75)
			p.contra_muro(s, "dispensador_agua", "O", 0.2)
	elif t == "juntas":
		cx, cz = (rect[0] + rect[2]) / 2, (rect[1] + rect[3]) / 2
		p.poner(s, "table", (cx - 0.9, cz), 0)
		p.poner(s, "table", (cx + 0.9, cz), 0)
		for k, dx in enumerate((-1.5, -0.5, 0.5, 1.5)):
			p.poner(s, "chair", (cx + dx, cz - 1.1), r.uniform(-20, 20))
			if k != 2:
				p.poner(s, "chair", (cx + dx, cz + 1.1), 180 + r.uniform(-20, 20))
			else:
				p.muebles.append((s, "chair", (cx + dx + 0.3, 0.2, cz + 1.6), 0, {"basis": volcada(r.uniform(0, 360))}))
		p.contra_muro(s, "pizarra", "N", 0.5, 0.9)
		p.contra_muro(s, "bookcaseClosed", "S", 0.15)
		p.contra_muro(s, "pottedPlant", "S", 0.85)
		p.contra_muro(s, "cuadro_empleado", "E", 0.5, 1.3)
	elif t == "gerencia":
		p.poner(s, "deskCorner", (rect[2] - 2.0, rect[1] + 2.0), 270)
		p.poner(s, "computerScreen", (rect[2] - 1.7, rect[1] + 1.6), 270, 0.76)
		p.poner(s, "chairDesk", (rect[2] - 2.9, rect[1] + 2.2), 90)
		p.contra_muro(s, "bookcaseClosedWide", "N", 0.2)
		p.contra_muro(s, "bookcaseClosedWide", "N", 0.4)
		p.contra_muro(s, "loungeSofa", "S", 0.4)
		p.poner(s, "tableCoffee", (rect[0] + ancho * 0.4, rect[3] - 2.4), 0)
		p.contra_muro(s, "pottedPlant", "O", 0.2)
		p.contra_muro(s, "planta_muerta", "S", 0.85)
		p.contra_muro(s, "cuadro_empleado", "O", 0.6, 1.3)
	elif t == "archivo":
		for f in range(int((fondo - 3) / 2.6)):
			z = rect[1] + 1.6 + f * 2.6
			for c in range(int((ancho - 4) / 1.65)):
				p.poner(s, r.choice(["bookcaseClosedWide", "bookcaseClosedWide", "bookcaseOpen"]), (rect[0] + 2.0 + c * 1.65, z), 0)
		for k in range(5):
			q = p.punto_libre(s, 0.8, 0.3)
			if q:
				p.poner(s, r.choice(["cardboardBoxClosed", "cardboardBoxOpen"]), q, r.uniform(0, 90))
		p.contra_muro(s, "archivador", "E", 0.3)
		p.contra_muro(s, "archivador", "E", 0.5)
	elif t == "cocina":
		p.contra_muro(s, "cocineta", "N", 0.35)
		p.contra_muro(s, "maquina_expendedora", "N", 0.75)
		p.contra_muro(s, "dispensador_agua", "E", 0.2)
		cx = (rect[0] + rect[2]) / 2
		for k, dx in enumerate((-2.0, 2.0)):
			cz = rect[1] + fondo * 0.6
			p.poner(s, "table", (cx + dx, cz), 90)
			p.poner(s, "chair", (cx + dx - 0.9, cz), 90 + r.uniform(-20, 20))
			p.poner(s, "chair", (cx + dx + 0.9, cz), 270 + r.uniform(-20, 20))
		p.contra_muro(s, "trashcan", "O", 0.8)
		p.contra_muro(s, "tablero_corcho", "S", 0.5, 1.2)
		p.contra_muro(s, "reloj", "O", 0.4, 1.9)
	elif t == "servidores":
		for f in range(int((fondo - 3) / 2.8)):
			z = rect[1] + 1.8 + f * 2.8
			for c in range(int((ancho - 3) / 0.75)):
				if c % 5 != 4:
					p.poner(s, "servidor", (rect[0] + 1.8 + c * 0.75, z), 180)
		p.contra_muro(s, "extintor", "O", 0.5, 0.3)
	elif t == "copias":
		p.contra_muro(s, "fotocopiadora", "N", 0.3)
		p.contra_muro(s, "fotocopiadora", "N", 0.65)
		p.contra_muro(s, "bookcaseOpen", "S", 0.3)
		p.contra_muro(s, "archivador", "S", 0.6)
		p.contra_muro(s, "archivador", "S", 0.75)
		for k in range(4):
			q = p.punto_libre(s, 0.8, 0.3)
			if q:
				p.poner(s, "cardboardBoxClosed", q, r.uniform(0, 90))
		p.contra_muro(s, "tablero_corcho", "E", 0.5, 1.2)
	elif t == "casilleros":
		for k in range(int((ancho - 2) / 1.3)):
			p.contra_muro(s, "casilleros", "N", (1.4 + k * 1.3) / ancho)
		for k in range(int((ancho - 4) / 1.3)):
			p.contra_muro(s, "casilleros", "S", (2.2 + k * 1.3) / ancho)
		p.poner(s, "loungeSofa", ((rect[0] + rect[2]) / 2, (rect[1] + rect[3]) / 2), 90)
	elif t == "pasillo":
		for rr in s.rects:
			largo = max(rr[2] - rr[0], rr[3] - rr[1])
			horizontal = (rr[2] - rr[0]) >= (rr[3] - rr[1])
			for k in range(int(largo / 7)):
				tt = (k + 0.5) / int(largo / 7)
				cosa = r.choice(["pottedPlant", "dispensador_agua", "planta_muerta", "extintor", "cuadro_abstracto", "cuadro_paisaje", "letrero_salida"])
				lado = r.choice(["N", "S"]) if horizontal else r.choice(["O", "E"])
				alto = {"extintor": 0.3, "letrero_salida": 2.15}.get(cosa, 1.4 if cosa.startswith("cuadro") else 0.0)
				p.contra_muro(s, cosa, lado, tt, alto, rect=rr)
	# Algo tirado: papeles por el suelo y, a veces, una caja.
	for k in range(max(1, int(s.area() / 45))):
		q = p.punto_libre(s, 1.0, 0.2)
		if q:
			p.poner(s, "papeles", q, r.uniform(0, 360), 0.011)


def manchar(p, s, intensidad):
	"""Sangre, huellas y agua en el suelo de la sala; una mano en algún muro."""
	r = p.rng
	cuantas = int(s.area() / 30 * intensidad) + (1 if r.random() < intensidad else 0)
	for k in range(cuantas):
		q = p.punto_libre(s, 0.8, 0.0)
		if not q:
			continue
		tipo = r.choice(["sangre_charco", "sangre_salpicadura", "sangre_arrastre", "sangre_huellas", "mancha_agua", "sangre_charco"])
		tam = {"sangre_arrastre": (3.0, 1.2), "sangre_huellas": (2.4, 1.0), "mancha_agua": (2.2, 2.2)}.get(tipo, (1.4, 1.4))
		esc = r.uniform(0.8, 1.3)
		p.calcos.append((tipo, (q[0], 0.012 + k * 0.0005, q[1]), r.uniform(0, 360), (tam[0] * esc, tam[1] * esc), None))
	if r.random() < intensidad * 0.8:
		rect = r.choice(s.rects)
		lado = r.choice("NSOE")
		t = r.uniform(0.2, 0.8)
		if lado in "NS":
			x = rect[0] + (rect[2] - rect[0]) * t
			z = rect[1] + 0.27 if lado == "N" else rect[3] - 0.27
			giro = 0 if lado == "N" else 180
		else:
			z = rect[1] + (rect[3] - rect[1]) * t
			x = rect[0] + 0.27 if lado == "O" else rect[2] - 0.27
			giro = 90 if lado == "O" else 270
		if not p.cerca_de_puerta(x, z, 0.8):
			p.calcos.append(("sangre_mano", (x, r.uniform(0.9, 1.5), z), giro, (0.6, 0.6), "muro"))
	# Un cadáver en una bolsa, de vez en cuando.
	if r.random() < intensidad * 0.35 and s.tipo != "pasillo":
		q = p.punto_libre(s, 1.5, 0.6)
		if q:
			g = r.uniform(0, 360)
			if p.poner(s, "bolsa_cadaver", q, g):
				p.calcos.append(("sangre_charco", (q[0], 0.011, q[1]), g, (2.2, 2.2), None))


def iluminar(p, s):
	r = p.rng
	suelo, color_suelo, luz, rotas, oscuro = TIPOS[s.tipo]
	for rr in s.rects:
		w, d = rr[2] - rr[0], rr[3] - rr[1]
		nx, nz = max(1, round(w / 8)), max(1, round(d / 8))
		for i in range(nx):
			for j in range(nz):
				x = rr[0] + w * (i + 0.5) / nx
				z = rr[1] + d * (j + 0.5) / nz
				tirada = r.randrange(10)
				estado = 0 if tirada >= rotas else (1 if tirada >= rotas // 3 else 2)
				color = luz
				if s.tipo == "pasillo" and r.random() < 0.18:
					color, estado = "#FF3A2A", 1  # luz de emergencia
				p.lamparas.append(((x, 2.5, z), estado, 10.0 if estado == 0 else 6.0, color))


# ------------------------------------------------------------------ puntos

def puntos(p, n_comida=8):
	r = p.rng
	inicio = p.inicio
	salas = [s for s in p.salas if s is not p.sala_en(*inicio) and s.tipo != "pasillo"]
	comida = []
	for s in sorted(salas, key=lambda s: -s.area()):
		for k in range(1 if s.area() < 100 else 2):
			q = p.punto_libre(s, 1.3, 0.9, comida, 4.0)
			if q:
				comida.append(q)
	r.shuffle(comida)
	salida = []
	for s in sorted(salas, key=lambda s: -math.hypot(s.centro()[0] - inicio[0], s.centro()[1] - inicio[1]))[:max(3, len(salas) // 2)]:
		q = p.punto_libre(s, 1.6, 1.0, salida + comida, 2.5)
		if q:
			salida.append(q)
	trampas = []
	pasillo = [s for s in p.salas if s.tipo == "pasillo"]
	for x, z, o, a in p.puertas:
		for lado in (-1.2, 1.2):
			q = (x, z + lado) if o == "h" else (x + lado, z)
			sp = p.sala_en(*q)
			if sp in pasillo and p.libre(q[0] - 0.4, q[1] - 0.4, q[0] + 0.4, q[1] + 0.4) and not p.sala_en(*q) is p.sala_en(*inicio):
				if math.hypot(q[0] - inicio[0], q[1] - inicio[1]) > 6:
					trampas.append(q)
	r.shuffle(trampas)
	# Rutas de patrulla: del pasillo, frente a una puerta, hasta el fondo de la sala.
	rutas = []
	for x, z, o, a in p.puertas:
		lados = [(x, z - 1.5), (x, z + 1.5)] if o == "h" else [(x - 1.5, z), (x + 1.5, z)]
		sa, sb = p.sala_en(*lados[0]), p.sala_en(*lados[1])
		if sa is None or sb is None:
			continue
		if sa.tipo != "pasillo" and sb.tipo == "pasillo":
			lados.reverse()
			sa, sb = sb, sa
		if sa.tipo != "pasillo" or sb.tipo == "pasillo" or sb is p.sala_en(*inicio):
			continue
		a1 = p.punto_libre(sb, 1.2, 0.8)
		a2 = p.punto_libre(sb, 1.2, 0.8, [a1] if a1 else [], 3.0)
		if a1 and a2:
			rutas.append([lados[0], lados[1], a1, a2, a1, lados[1]])
	for s in pasillo:
		for rr in s.rects:
			if rr[2] - rr[0] > 14:
				zc = (rr[1] + rr[3]) / 2
				rutas.append([(rr[0] + 3, zc), (rr[2] - 3, zc)])
			elif rr[3] - rr[1] > 14:
				xc = (rr[0] + rr[2]) / 2
				rutas.append([(xc, rr[1] + 3), (xc, rr[3] - 3)])
	lejos = lambda ruta: all(math.hypot(q[0] - inicio[0], q[1] - inicio[1]) > 7 for q in ruta)
	rutas = [ru for ru in rutas if lejos(ru)]
	r.shuffle(rutas)
	tiradores = []
	for s in salas:
		if s.area() < 60:
			continue
		a1 = p.punto_libre(s, 1.5, 1.0)
		a2 = p.punto_libre(s, 1.5, 1.0, [a1] if a1 else [], 2.5) if a1 else None
		if a1 and a2 and math.hypot(a1[0] - a2[0], a1[1] - a2[1]) < 6:
			tiradores.append([a1, a2])
	tiradores = [ru for ru in tiradores if lejos(ru)]
	r.shuffle(tiradores)
	entradas = []
	for s in pasillo:
		for rr in s.rects:
			if rr[2] - rr[0] >= rr[3] - rr[1]:
				zc = (rr[1] + rr[3]) / 2
				entradas += [(rr[0] + 1.5, zc), (rr[2] - 1.5, zc)]
			else:
				xc = (rr[0] + rr[2]) / 2
				entradas += [(xc, rr[1] + 1.5), (xc, rr[3] - 1.5)]
	entradas = [e for e in entradas if math.hypot(e[0] - inicio[0], e[1] - inicio[1]) > 8]
	return {"Comida": comida, "Salida": salida, "Trampas": trampas[:10], "Entradas": entradas[:6]}, rutas[:10], tiradores[:5]


# ------------------------------------------------------------------ escribir

def escribir(p, pts, rutas, tiradores, muebles_fijos=None, lamparas_fijas=None, niebla_fija=None, muros_fijos=None):
	e = Escena()
	n = p.n
	e.nodo("Piso%d" % n, "Node3D", None, [
		("script", e.ext_res("Script", "res://pisos/piso.gd")),
		("numero", str(n)),
		("limite_min", "Vector2(%s, %s)" % (fmt(p.x0 + 3), fmt(p.z0 + 3))),
		("limite_max", "Vector2(%s, %s)" % (fmt(p.x1 - 3), fmt(p.z1 - 3))),
	])
	ancho, fondo = p.x1 - p.x0, p.z1 - p.z0
	# Suelo base (choque) y, encima, el suelo de cada sala con su textura y color.
	forma = e.sub_res("BoxShape3D", "suelo_f", [("size", "Vector3(%s, 0.2, %s)" % (ancho, fondo))])
	mat_base = e.sub_res("StandardMaterial3D", "suelo_m", [("albedo_color", color_godot("#1E1F22")), ("roughness", "0.9")])
	malla = e.sub_res("BoxMesh", "suelo_b", [("material", mat_base), ("size", "Vector3(%s, 0.2, %s)" % (ancho, fondo))])
	e.nodo("Suelo", "StaticBody3D", ".", [("transform", transform(((p.x0 + p.x1) / 2, -0.1, (p.z0 + p.z1) / 2)))])
	e.nodo("CollisionShape3D", "CollisionShape3D", "Suelo", [("shape", forma)])
	e.nodo("MeshInstance3D", "MeshInstance3D", "Suelo", [("mesh", malla)])
	e.nodo("Mapa", "Node3D", ".")
	e.nodo("Suelos", "Node3D", "Mapa")
	for s in p.salas:
		tex, col, luz, rotas, osc = TIPOS[s.tipo]
		escala = {"baldosa": 0.25, "alfombra": 0.3, "madera": 0.22}[tex]
		mat = e.sub_res("StandardMaterial3D", "piso_" + s.tipo, [
			("albedo_color", color_godot(col)),
			("albedo_texture", e.ext_res("Texture2D", "res://texturas/%s.png" % tex)),
			("roughness", "0.85" if tex != "baldosa" else "0.6"),
			("uv1_scale", "Vector3(%s, %s, %s)" % (escala, escala, escala)),
			("uv1_triplanar", "true"),
			("uv1_world_triplanar", "true"),
		])
		for i, rr in enumerate(s.rects):
			b = e.sub_res("BoxMesh", ("pb", s.tipo, rr[2] - rr[0], rr[3] - rr[1]), [("material", mat), ("size", "Vector3(%s, 0.01, %s)" % (rr[2] - rr[0], rr[3] - rr[1]))])
			e.nodo("%s%s" % (s.nombre, i + 1 if len(s.rects) > 1 else ""), "MeshInstance3D", "Mapa/Suelos", [
				("transform", transform(((rr[0] + rr[2]) / 2, 0.005, (rr[1] + rr[3]) / 2))),
				("cast_shadow", "0"),
				("mesh", b)])
	# Muros
	e.nodo("Muros", "Node3D", "Mapa")
	mat_muro = e.sub_res("StandardMaterial3D", "muro", [
		("albedo_color", color_godot(MUROS[n])),
		("albedo_texture", e.ext_res("Texture2D", "res://texturas/muro.png")),
		("roughness", "0.9"),
		("uv1_scale", "Vector3(0.35, 0.385, 0.35)"),
		("uv1_triplanar", "true"),
		("uv1_world_triplanar", "true"),
		("distance_fade_mode", "2"),
		("distance_fade_min_distance", "9.5"),
		("distance_fade_max_distance", "11.0"),
	])
	lista = muros_fijos or []
	if not muros_fijos:
		for o, ax, az, bx, bz in p.muros():
			if o == "h":
				lista.append(("%s" % ("Muro"), ((ax + bx) / 2, az), (bx - ax + GROSOR, GROSOR)))
			else:
				lista.append(("Muro", (ax, (az + bz) / 2), (GROSOR, bz - az + GROSOR)))
	for i, (nombre, (cx, cz), (sx, sz)) in enumerate(lista):
		nm = "%s%d" % (nombre, i + 1) if nombre == "Muro" else nombre
		f = e.sub_res("BoxShape3D", ("mf", sx, sz), [("size", "Vector3(%s, %s, %s)" % (fmt(sx), ALTO_MURO, fmt(sz)))])
		m = e.sub_res("BoxMesh", ("mm", sx, sz), [("material", mat_muro), ("size", "Vector3(%s, %s, %s)" % (fmt(sx), ALTO_MURO, fmt(sz)))])
		e.nodo(nm, "StaticBody3D", "Mapa/Muros", [("transform", transform((cx, ALTO_MURO / 2, cz)))])
		e.nodo("CollisionShape3D", "CollisionShape3D", "Mapa/Muros/" + nm, [("shape", f)])
		e.nodo("MeshInstance3D", "MeshInstance3D", "Mapa/Muros/" + nm, [("mesh", m)])
	# Niebla por sala
	e.nodo("Niebla", "Node3D", "Mapa")
	niebla = e.ext_res("Script", "res://niebla_sala.gd")
	if niebla_fija:
		for nombre, pos, tam, osc in niebla_fija:
			b = e.sub_res("BoxMesh", ("nb", tam), [("size", "Vector3(%s, 2.62, %s)" % (fmt(tam[0]), fmt(tam[1])))])
			props = [("transform", transform((pos[0], 1.31, pos[1]))), ("mesh", b), ("script", niebla)]
			if osc is not None:
				props.append(("oscuridad", fmt(osc)))
			e.nodo(nombre, "MeshInstance3D", "Mapa/Niebla", props)
	else:
		for s in p.salas:
			osc = TIPOS[s.tipo][4]
			for i, rr in enumerate(s.rects):
				tam = (rr[2] - rr[0] - 0.52, rr[3] - rr[1] - 0.52)
				b = e.sub_res("BoxMesh", ("nb", tam), [("size", "Vector3(%s, 2.62, %s)" % (fmt(tam[0]), fmt(tam[1])))])
				e.nodo("%s%s" % (s.nombre, i + 1 if len(s.rects) > 1 else ""), "MeshInstance3D", "Mapa/Niebla", [
					("transform", transform(((rr[0] + rr[2]) / 2, 1.31, (rr[1] + rr[3]) / 2))),
					("mesh", b), ("script", niebla), ("oscuridad", fmt(osc))])
	# Muebles por sala
	e.nodo("Muebles", "Node3D", "Mapa")
	mueble = e.ext_res("Script", "res://mueble.gd")
	usados = {}
	salas_con = []
	for s, nombre, pos, giro, extra in (muebles_fijos or []) + p.muebles:
		sala = s if isinstance(s, str) else s.nombre
		if sala not in salas_con:
			salas_con.append(sala)
			e.nodo(sala, "Node3D", "Mapa/Muebles")
		usados[(sala, nombre)] = usados.get((sala, nombre), 0) + 1
		k = usados[(sala, nombre)]
		nm = nombre[0].upper() + nombre[1:]
		nm = "".join(w[:1].upper() + w[1:] for w in nm.split("_")) + ("" if k == 1 else str(k))
		ruta, tam, esc, solido, rep = CATALOGO[nombre]
		props = [("transform", transform(pos, giro, extra.get("basis"))), ("script", mueble), ("modelo", e.ext_res("PackedScene", ruta))]
		if esc != 2.0:
			props.append(("escala", fmt(esc)))
		if nombre in NO_SOLIDOS or extra.get("basis"):
			props.append(("solido", "false"))
		if not rep:
			props.append(("repintar", "false"))
		if nombre in EN_MURO:
			props.append(("desvanecer", "true"))
		e.nodo(nm, "Node3D", "Mapa/Muebles/" + sala, props)
	# Calcos: sangre, huellas, agua.
	e.nodo("Manchas", "Node3D", "Mapa")
	for i, (tex, pos, giro, tam, muro) in enumerate(p.calcos):
		col = "#4A0606" if tex.startswith("sangre") else "#101412"
		alfa = 0.92 if tex.startswith("sangre") else 0.5
		mat = e.sub_res("StandardMaterial3D", ("calco", tex), [
			("transparency", "1"),
			("cull_mode", "2"),
			("albedo_color", color_godot(col, alfa)),
			("albedo_texture", e.ext_res("Texture2D", "res://texturas/%s.png" % tex)),
			("roughness", "0.25" if tex.startswith("sangre") else "0.4"),
		] + ([("distance_fade_mode", "2"), ("distance_fade_min_distance", "9.5"), ("distance_fade_max_distance", "11.0")] if muro else []))
		if muro:
			b = e.sub_res("QuadMesh", ("cq", tex, tam), [("material", mat), ("size", "Vector2(%s, %s)" % (fmt(tam[0]), fmt(tam[1])))])
		else:
			b = e.sub_res("PlaneMesh", ("cp", tex, round(tam[0], 1), round(tam[1], 1)), [("material", mat), ("size", "Vector2(%s, %s)" % (fmt(round(tam[0], 1)), fmt(round(tam[1], 1))))])
		e.nodo("%s%d" % ("".join(w.capitalize() for w in tex.split("_")), i + 1), "MeshInstance3D", "Mapa/Manchas", [
			("transform", transform(pos, giro)), ("cast_shadow", "0"), ("mesh", b)])
	# Lámparas
	e.nodo("Lamparas", "Node3D", ".")
	lamp = e.ext_res("PackedScene", "res://lampara.tscn")
	for i, l in enumerate(lamparas_fijas or p.lamparas):
		if len(l) == 5:
			nombre, pos, estado, energia, color = l
		else:
			pos, estado, energia, color = l
			nombre = "Lampara%d" % (i + 1)
		props = [("transform", transform(pos))]
		if estado:
			props.append(("estado", str(estado)))
		if energia != 10.0:
			props.append(("energia", fmt(energia)))
		if color:
			props.append(("color", color_godot(color)))
		e.nodo(nombre, None, "Lamparas", props, lamp)
	# Puntos y rutas (Marker3D: se ven y se mueven en el editor).
	e.nodo("Puntos", "Node3D", ".")
	e.nodo("Inicio", "Marker3D", "Puntos", [("transform", transform((p.inicio[0], 0, p.inicio[1])))])
	for grupo, marcas in pts.items():
		e.nodo(grupo, "Node3D", "Puntos")
		for i, q in enumerate(marcas):
			e.nodo("P%d" % (i + 1), "Marker3D", "Puntos/" + grupo, [("transform", transform((q[0], 0, q[1])))])
	e.nodo("Rutas", "Node3D", ".")
	for grupo, marcas in (("Humanos", rutas), ("Tiradores", tiradores)):
		e.nodo(grupo, "Node3D", "Rutas")
		for i, ruta in enumerate(marcas):
			e.nodo("Ruta%d" % (i + 1), "Node3D", "Rutas/" + grupo)
			for k, q in enumerate(ruta):
				e.nodo("P%d" % (k + 1), "Marker3D", "Rutas/%s/Ruta%d" % (grupo, i + 1), [("transform", transform((q[0], 0, q[1])))])
	os.makedirs(os.path.join(RAIZ, "pisos"), exist_ok=True)
	with open(os.path.join(RAIZ, "pisos", "piso_%d.tscn" % n), "w") as f:
		f.write(e.texto())
	print("piso", n, ":", len(p.salas), "salas,", len(lista), "muros,", len(p.muebles) + len(muebles_fijos or []), "muebles,",
		len(p.calcos), "manchas,", len(lamparas_fijas or p.lamparas), "lámparas, comida", len(pts["Comida"]),
		"salida", len(pts["Salida"]), "trampas", len(pts["Trampas"]), "rutas", len(rutas), "tiradores", len(tiradores))


# ------------------------------------------------------------------ los pisos

def piso_1():
	p = Plano(1, 26, 20, 101)
	p.sala("Pasillo", "pasillo", (-13, -2, 13, 2))
	p.sala("Recepcion", "recepcion", (-13, -10, -3, -2))
	p.sala("Oficina", "oficina", (-3, -10, 13, -2))
	p.sala("Cocina", "cocina", (-13, 2, 0, 10))
	p.sala("Copias", "copias", (0, 2, 13, 10))
	p.puerta(-8, -2, "h")
	p.puerta(5, -2, "h")
	p.puerta(-3, -6, "v")
	p.puerta(-6, 2, "h")
	p.puerta(7, 2, "h")
	p.puerta(0, 6, "v")
	p.inicio = (-8, -6)
	return p


def piso_2():
	p = Plano(2, 36, 28, 202)
	p.sala("Pasillo", "pasillo", (-18, -2, 18, 2))
	p.sala("Recepcion", "recepcion", (-18, -14, -8, -2))
	p.sala("OficinaA", "oficina", (-8, -14, 6, -2))
	p.sala("Juntas", "juntas", (6, -14, 18, -2))
	p.sala("Cocina", "cocina", (-18, 2, -6, 14))
	p.sala("AreaAbierta", "abierta", (-6, 2, 10, 14))
	p.sala("Archivo", "archivo", (10, 2, 18, 14))
	p.puerta(-13, -2, "h")
	p.puerta(-1, -2, "h")
	p.puerta(12, -2, "h")
	p.puerta(6, -9, "v")
	p.puerta(-12, 2, "h")
	p.puerta(-2, 2, "h")
	p.puerta(6, 2, "h")
	p.puerta(14, 2, "h")
	p.puerta(-6, 9, "v")
	p.inicio = (-13, -8)
	return p


def piso_4():
	p = Plano(4, 60, 44, 404)
	p.sala("Pasillo", "pasillo", (-30, -2, 30, 2), (-2, -22, 2, -2), (-2, 2, 2, 22))
	p.sala("Recepcion", "recepcion", (-30, -22, -18, -2))
	p.sala("OficinaA", "oficina", (-18, -22, -2, -12))
	p.sala("Gerencia", "gerencia", (-18, -12, -2, -2))
	p.sala("Juntas", "juntas", (2, -22, 16, -10))
	p.sala("Copias", "copias", (2, -10, 16, -2))
	p.sala("AreaAbierta", "abierta", (16, -22, 30, -2))
	p.sala("Cocina", "cocina", (-30, 2, -16, 12))
	p.sala("Casilleros", "casilleros", (-30, 12, -16, 22))
	p.sala("OficinaB", "oficina", (-16, 2, -2, 22))
	p.sala("Servidores", "servidores", (2, 2, 14, 12))
	p.sala("Archivo", "archivo", (2, 12, 14, 22))
	p.sala("AreaAbierta2", "abierta", (14, 2, 30, 22))
	for d in [(-24, -2, "h"), (-2, -17, "v"), (-10, -2, "h"), (-18, -7, "v"), (2, -16, "v"), (9, -2, "h"), (16, -6, "v"),
			(23, -2, "h"), (-23, 2, "h"), (-23, 12, "h"), (-16, 17, "v"), (-9, 2, "h"), (-2, 12, "v"), (8, 2, "h"),
			(2, 17, "v"), (14, 7, "v"), (22, 2, "h"), (-10, -12, "h")]:
		p.puerta(*d)
	p.inicio = (-24, -12)
	return p


def piso_5():
	p = Plano(5, 72, 52, 505)
	p.sala("Pasillo", "pasillo", (-36, -11, 36, -7), (-36, 7, 36, 11), (-2, -26, 2, -11), (-2, -7, 2, 7), (-2, 11, 2, 26))
	p.sala("Recepcion", "recepcion", (-36, -26, -24, -11))
	p.sala("OficinaA", "oficina", (-24, -26, -12, -11))
	p.sala("Juntas", "juntas", (-12, -26, -2, -11))
	p.sala("Gerencia", "gerencia", (2, -26, 14, -11))
	p.sala("AreaAbierta", "abierta", (14, -26, 36, -11))
	p.sala("Cocina", "cocina", (-36, -7, -22, 7))
	p.sala("Copias", "copias", (-22, -7, -12, 7))
	p.sala("Servidores", "servidores", (-12, -7, -2, 7))
	p.sala("Archivo", "archivo", (2, -7, 12, 7))
	p.sala("OficinaB", "oficina", (12, -7, 26, 7))
	p.sala("Casilleros", "casilleros", (26, -7, 36, 7))
	p.sala("AreaAbierta2", "abierta", (-36, 11, -14, 26))
	p.sala("OficinaC", "oficina", (-14, 11, -2, 26))
	p.sala("Juntas2", "juntas", (2, 11, 16, 26))
	p.sala("Archivo2", "archivo", (16, 11, 26, 26))
	p.sala("Gerencia2", "gerencia", (26, 11, 36, 26))
	for d in [(-30, -11, "h"), (-18, -11, "h"), (-7, -11, "h"), (-24, -18, "v"), (8, -11, "h"), (2, -18, "v"),
			(20, -11, "h"), (30, -11, "h"), (-29, -7, "h"), (-29, 7, "h"), (-17, -7, "h"), (-7, 7, "h"), (-2, 0, "v"),
			(2, 3, "v"), (7, -7, "h"), (19, 7, "h"), (19, -7, "h"), (31, 7, "h"), (-25, 11, "h"), (-8, 11, "h"),
			(-14, 18, "v"), (9, 11, "h"), (21, 11, "h"), (26, 18, "v"), (31, 11, "h"), (-22, 0, "v")]:
		p.puerta(*d)
	p.inicio = (-30, -18)
	return p


# --- el piso 3 es el mapa original, sacado de main.tscn tal cual.
def piso_3():
	p = Plano(3, 48, 36, 303)
	p.sala("Pasillo", "pasillo", (-24, -2, 24, 2))
	p.sala("OficinaA", "oficina", (-24, -18, -12, -2))
	p.sala("OficinaB", "oficina", (-12, -18, 0, -2))
	p.sala("Juntas", "juntas", (0, -18, 12, -2))
	p.sala("Gerencia", "gerencia", (12, -18, 24, -2))
	p.sala("Recepcion", "recepcion", (-24, 2, -12, 18))
	p.sala("AreaAbierta", "abierta", (-12, 2, 12, 18))
	p.sala("Archivo", "archivo", (12, 2, 24, 18))
	for d in [(-18, -2, "h"), (-6, -2, "h"), (6, -2, "h"), (18, -2, "h"), (-18, 2, "h"), (-4, 2, "h"), (4, 2, "h"),
			(18, 2, "h"), (-12, -12, "v"), (12, -8, "v"), (-12, 12, "v"), (12, 14, "v")]:
		p.puerta(*d)
	p.inicio = (-18, 10)
	return p


def original():
	"""Muros, muebles, niebla y lámparas del main.tscn original (dev, antes de los pisos)."""
	s = open(os.path.join(RAIZ, "herramientas", "mapa_original.tscn.txt")).read()
	ext = dict((m.group(2), m.group(1)) for m in re.finditer(r'\[ext_resource type="PackedScene"[^\]]*path="([^"]+)" id="([^"]+)"\]', s))
	formas = dict(re.findall(r'\[sub_resource type="BoxShape3D" id="Forma_(\w+)"\]\nsize = Vector3\(([^)]*)\)', s))
	muros = []
	for m in re.finditer(r'\[node name="(\w+)" type="StaticBody3D" parent="Mapa/Muros"[^\]]*\]\ntransform = Transform3D\(([^)]*)\)', s):
		t = [float(x) for x in m.group(2).split(",")]
		sz = [float(x) for x in formas[m.group(1)].split(",")]
		muros.append((m.group(1), (t[9], t[11]), (sz[0], sz[2])))
	muebles = []
	inv = {v[0]: k for k, v in CATALOGO.items()}
	for m in re.finditer(r'\[node name="(\w+)" type="Node3D" parent="Mapa/Muebles/(\w+)"[^\]]*\]\ntransform = Transform3D\(([^)]*)\)\nscript = ExtResource\("30_mueble"\)\nmodelo = ExtResource\("(\w+)"\)\n', s):
		t = [float(x) for x in m.group(3).split(",")]
		nombre = inv[ext[m.group(4)]]
		giro = math.degrees(math.atan2(t[2], t[0]))
		muebles.append((m.group(2), nombre, (t[9], t[10], t[11]), giro, {}))
	niebla = []
	tam = dict(re.findall(r'\[sub_resource type="BoxMesh" id="Caja_niebla_(\w+)"\]\nsize = Vector3\(([^)]*)\)', s))
	for m in re.finditer(r'\[node name="(\w+)" type="MeshInstance3D" parent="Mapa/Niebla"[^\]]*\]\ntransform = Transform3D\(([^)]*)\)\nmesh = [^\n]*\nscript = [^\n]*\n(oscuridad = ([\d.]+)\n)?', s):
		t = [float(x) for x in m.group(2).split(",")]
		sz = [float(x) for x in tam[m.group(1)].split(",")]
		niebla.append((m.group(1), (t[9], t[11]), (sz[0], sz[2]), float(m.group(4)) if m.group(4) else None))
	lamparas = []
	for m in re.finditer(r'\[node name="(\w+)" parent="Lamparas"[^\]]*\]\ntransform = Transform3D\(([^)]*)\)\n((?:\w+ = [^\n]*\n)*)', s):
		t = [float(x) for x in m.group(2).split(",")]
		props = dict(re.findall(r"(\w+) = ([^\n]*)", m.group(3)))
		lamparas.append((m.group(1), (t[9], t[10], t[11]), int(props.get("estado", 0)), float(props.get("energia", 10.0)), None))
	return muros, muebles, niebla, lamparas


ORIGINAL_PUNTOS = {
	"Comida": [(-18, -12), (-22, -5), (-6, -14), (-3, -10), (-10, -5), (6, -10), (6, -4), (10, -14), (20, -4), (-8, 14),
		(8, 6), (-6, 12), (-2, 6), (14, 7), (22, 12)],
	"Salida": [(20, -14), (9, -15), (21, 16), (-19, -15)],
	"Trampas": [(18, -3.2), (19.6, 13.8), (-6, -3), (6, -3), (-4, 3), (4, 3), (0, 0.8), (-12, 0.5), (12, -0.5)],
	"Entradas": [(-22, 0), (22, 0)],
}
ORIGINAL_RUTAS = [
	[(-20, 0), (20, 0)],
	[(-18, 0), (-18, -13), (-22, -13), (-18, -13)],
	[(-6, 0), (-6, -9), (-10, -9), (-6, -9)],
	[(6, 0), (6, -3), (10, -3), (10, -14), (10, -3), (6, -3)],
	[(18, 0), (18, -13), (14, -13), (18, -13)],
	[(-4, 0), (-4, 7), (4, 7), (4, 0)],
	[(18, 0), (18, 13), (14, 13), (18, 13)],
]
ORIGINAL_TIRADORES = [[(0, 6), (0, 9)], [(9, -6), (9, -9)], [(15, -8), (15, -12)]]


def ocupar_fijos(p, muebles):
	for sala, nombre, pos, giro, extra in muebles:
		if nombre in NO_SOLIDOS:
			continue
		tam = CATALOGO[nombre][1]
		w, d = (tam[0], tam[2]) if round(giro) % 180 == 0 else (tam[2], tam[0])
		p.ocupado.append((pos[0] - w / 2, pos[2] - d / 2, pos[0] + w / 2, pos[2] + d / 2))


def decorar(p, solo_extra=False):
	for s in p.salas:
		if not solo_extra:
			amueblar(p, s)
		iluminar(p, s)
		manchar(p, s, 0.35 + 0.12 * p.n + (0.25 if s.tipo in ("archivo", "servidores", "casilleros") else 0.0))


def main():
	for hacer in (piso_1, piso_2, piso_4, piso_5):
		p = hacer()
		ocupar_inicio(p)
		decorar(p)
		pts, rutas, tiradores = puntos(p)
		escribir(p, pts, rutas, tiradores)
		if os.environ.get("PREVIA"):
			vista_previa(p, pts, rutas, tiradores, os.environ["PREVIA"])
	# Piso 3: el original, con decoración nueva en lo que quedó libre.
	p = piso_3()
	muros, muebles, niebla, lamparas = original()
	ocupar_fijos(p, muebles)
	ocupar_inicio(p)
	for s in p.salas:
		extra_piso3(p, s)
		manchar(p, s, 0.7 + (0.25 if s.tipo == "archivo" else 0.0))
	lamparas = [(n, pos, est, en, TIPOS[p.sala_en(pos[0], pos[2]).tipo][2]) for n, pos, est, en, c in lamparas]
	escribir(p, ORIGINAL_PUNTOS, ORIGINAL_RUTAS, ORIGINAL_TIRADORES, muebles, lamparas, niebla, muros)
	if os.environ.get("PREVIA"):
		vista_previa(p, ORIGINAL_PUNTOS, ORIGINAL_RUTAS, ORIGINAL_TIRADORES, os.environ["PREVIA"], muebles, muros)


def ocupar_inicio(p):
	# Donde aparece el zombi queda despejado.
	x, z = p.inicio
	p.ocupado.append((x - 1.2, z - 1.2, x + 1.2, z + 1.2))


def extra_piso3(p, s):
	"""Al mapa original solo se le suman cosas en los muros y alguna pieza suelta."""
	r = p.rng
	murales = {"recepcion": ["cuadro_paisaje", "reloj", "dispensador_agua"], "oficina": ["tablero_corcho", "archivador", "reloj"],
		"abierta": ["fotocopiadora", "cuadro_abstracto", "dispensador_agua", "reloj"], "juntas": ["pizarra", "cuadro_empleado"],
		"gerencia": ["cuadro_empleado", "planta_muerta"], "archivo": ["archivador", "extintor"],
		"pasillo": ["extintor", "letrero_salida", "cuadro_abstracto", "dispensador_agua", "letrero_salida", "planta_muerta"]}
	for k, cosa in enumerate(murales.get(s.tipo, [])):
		alto = {"extintor": 0.3, "letrero_salida": 2.15, "reloj": 1.9, "pizarra": 0.9, "tablero_corcho": 1.2}.get(cosa, 1.4 if cosa.startswith("cuadro") else 0.0)
		for intento in range(8):
			lado = r.choice("NS") if s.tipo == "pasillo" else r.choice("NSOE")
			if p.contra_muro(s, cosa, lado, r.uniform(0.12, 0.88), alto):
				break
	iluminar_extra = False
	for k in range(max(1, int(s.area() / 60))):
		q = p.punto_libre(s, 1.0, 0.2)
		if q:
			p.poner(s, "papeles", q, r.uniform(0, 360), 0.011)



def vista_previa(p, pts, rutas, tiradores, carpeta, muebles_fijos=(), muros_fijos=None):
	"""Dibuja el plano desde arriba en un PNG (solo para revisar; necesita Pillow)."""
	from PIL import Image, ImageDraw
	esc = 12
	W, H = (p.x1 - p.x0) * esc + 40, (p.z1 - p.z0) * esc + 40
	img = Image.new("RGB", (W, H), (20, 20, 22))
	d = ImageDraw.Draw(img)
	P = lambda x, z: (20 + (x - p.x0) * esc, 20 + (z - p.z0) * esc)
	for s in p.salas:
		col = TIPOS[s.tipo][1].lstrip("#")
		c = tuple(int(col[i:i + 2], 16) for i in (0, 2, 4))
		for rr in s.rects:
			d.rectangle([P(rr[0], rr[1]), P(rr[2], rr[3])], fill=c)
		cx, cz = s.centro()
		d.text(P(cx - 2, cz - 0.5), s.nombre, fill=(255, 255, 255))
	for sala, nombre, pos, giro, extra in list(muebles_fijos) + p.muebles:
		tam = CATALOGO[nombre][1]
		w, dd = (tam[0], tam[2]) if round(giro) % 180 == 0 else (tam[2], tam[0])
		col = (150, 150, 150) if nombre in NO_SOLIDOS else (210, 190, 140)
		if nombre in EN_MURO:
			col = (90, 200, 255)
		d.rectangle([P(pos[0] - w / 2, pos[2] - dd / 2), P(pos[0] + w / 2, pos[2] + dd / 2)], outline=col)
	if muros_fijos:
		for n, (cx, cz), (sx, sz) in muros_fijos:
			d.rectangle([P(cx - sx / 2, cz - sz / 2), P(cx + sx / 2, cz + sz / 2)], fill=(230, 230, 230))
	else:
		for o, ax, az, bx, bz in p.muros():
			d.rectangle([P(ax - 0.25, az - 0.25), P(bx + 0.25, bz + 0.25)], fill=(230, 230, 230))
	for ruta in rutas:
		d.line([P(*q) for q in ruta + ruta[:1]], fill=(255, 140, 0), width=1)
	for ruta in tiradores:
		d.line([P(*q) for q in ruta], fill=(255, 0, 255), width=3)
	marca = {"Comida": (80, 255, 80), "Salida": (80, 160, 255), "Trampas": (255, 60, 60), "Entradas": (255, 255, 0)}
	for g, lista in pts.items():
		for q in lista:
			x, y = P(*q)
			d.ellipse([x - 4, y - 4, x + 4, y + 4], fill=marca[g])
	x, y = P(*p.inicio)
	d.rectangle([x - 6, y - 6, x + 6, y + 6], outline=(255, 255, 255), width=2)
	img.save(os.path.join(carpeta, "piso_%d.png" % p.n))


if __name__ == "__main__":
	main()
