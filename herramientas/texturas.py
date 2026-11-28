# Genera las texturas del edificio en texturas/: suelos (baldosa, alfombra,
# madera), muro sucio y manchas (sangre, huellas, agua). Todas en grises o con
# alfa para teñirlas desde Godot con el color de cada sala.
# Uso: python herramientas/texturas.py texturas
import sys, math, random
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

DEST = sys.argv[1]
rng = np.random.default_rng(3)


def ruido_periodico(n, escalas=(4, 8, 16, 32), pesos=(0.5, 0.25, 0.15, 0.1)):
	"""Ruido que se repite sin costura (suma de rejillas interpoladas que dan la vuelta)."""
	total = np.zeros((n, n))
	for e, w in zip(escalas, pesos):
		g = rng.random((e, e))
		g = np.vstack([g, g[:1]])
		g = np.hstack([g, g[:, :1]])
		img = Image.fromarray((g * 255).astype(np.uint8)).resize((n + n // e, n + n // e), Image.BICUBIC)
		a = np.asarray(img, dtype=float)[:n, :n] / 255.0
		total += a * w
	return total / sum(pesos)


def guardar(arr, nombre, modo="L"):
	Image.fromarray(np.clip(arr * 255, 0, 255).astype(np.uint8), modo).save("%s/%s.png" % (DEST, nombre))


n = 512
# Baldosa de oficina: 4x4 losetas con juntas oscuras y mugre.
r = ruido_periodico(n)
y, x = np.mgrid[0:n, 0:n]
junta = ((x % 128) < 3) | ((y % 128) < 3)
base = 0.78 + (r - 0.5) * 0.25
for i in range(4):
	for j in range(4):
		base[i * 128:(i + 1) * 128, j * 128:(j + 1) * 128] += rng.uniform(-0.05, 0.05)
base[junta] *= 0.55
guardar(base, "baldosa")

# Alfombra: fibra fina y manchas grandes.
fino = rng.random((n, n))
alf = 0.7 + (fino - 0.5) * 0.18 + (ruido_periodico(n, (2, 4, 8), (0.6, 0.3, 0.1)) - 0.5) * 0.35
guardar(alf, "alfombra")

# Madera: tablas a lo largo de x, vetas con ruido.
vetas = ruido_periodico(n, (4, 8, 64), (0.3, 0.3, 0.4))
mad = 0.62 + 0.18 * np.sin((y / 7.0) + vetas * 12) * 0.5
tabla = (y // 64)
desfase = (tabla * 173) % n
for t in range(8):
	fila = slice(t * 64, (t + 1) * 64)
	mad[fila] += rng.uniform(-0.08, 0.08)
	corte = (x + desfase[t * 64, 0]) % n < 3
	mad[fila][corte[fila]] *= 0.6
mad[(y % 64) < 2] *= 0.55
guardar(mad, "madera")

# Muro: pintura gastada, chorreones verticales y la parte baja más sucia.
m = 0.8 + (ruido_periodico(n, (4, 16, 64), (0.4, 0.3, 0.3)) - 0.5) * 0.25
chorro = ruido_periodico(n, (64, 128), (0.5, 0.5))
m -= np.clip(chorro - 0.6, 0, 1) * 0.6 * (y / n)
m -= (y / n) ** 6 * 0.35
guardar(m, "muro")


def mancha(nombre, dibujar, tam=256, desenfoque=1.5):
	img = Image.new("L", (tam, tam), 0)
	d = ImageDraw.Draw(img)
	random.seed(nombre)
	dibujar(d, tam)
	img = img.filter(ImageFilter.GaussianBlur(desenfoque))
	color = Image.new("RGB", (tam, tam), (255, 255, 255))
	color.putalpha(img)
	color.save("%s/%s.png" % (DEST, nombre))


def charco(d, t):
	c = t / 2
	for i in range(28):
		a = random.uniform(0, 2 * math.pi)
		dist = random.uniform(0, t * 0.22)
		rad = random.uniform(t * 0.06, t * 0.18)
		px, py = c + math.cos(a) * dist, c + math.sin(a) * dist
		d.ellipse([px - rad, py - rad * 0.8, px + rad, py + rad * 0.8], fill=random.randint(200, 255))
	for i in range(30):
		a = random.uniform(0, 2 * math.pi)
		dist = random.uniform(t * 0.28, t * 0.46)
		rad = random.uniform(2, 7)
		px, py = c + math.cos(a) * dist, c + math.sin(a) * dist
		d.ellipse([px - rad, py - rad, px + rad, py + rad], fill=230)


def salpicadura(d, t):
	c = t / 2
	d.ellipse([c - 30, c - 24, c + 30, c + 24], fill=255)
	for i in range(40):
		a = random.uniform(-0.6, 0.6) + random.choice([0, math.pi])
		dist = random.uniform(30, t * 0.48)
		rad = max(1.5, 10 - dist / 14)
		px, py = c + math.cos(a) * dist, c + math.sin(a) * dist * 0.7
		d.ellipse([px - rad, py - rad, px + rad, py + rad], fill=240)
		d.line([c, c, px, py], fill=200, width=int(rad))


def arrastre(d, t):
	# Un rastro largo: alguien arrastró algo.
	px = t * 0.1
	for i in range(60):
		px2 = px + t * 0.014
		ancho = 18 + 10 * math.sin(i * 0.3) + random.uniform(-4, 4)
		inten = int(255 * (1 - i / 75))
		d.rectangle([px, t / 2 - ancho, px2 + 2, t / 2 + ancho], fill=inten)
		for k in range(3):
			yy = t / 2 + random.uniform(-ancho, ancho)
			d.line([px, yy, px2, yy], fill=max(0, inten - 90), width=2)
		px = px2


def huellas(d, t):
	for i in range(6):
		lado = 1 if i % 2 else -1
		px = t * 0.12 + i * t * 0.15
		py = t / 2 + lado * 22
		inten = 255 - i * 30
		d.ellipse([px - 14, py - 9, px + 14, py + 9], fill=inten)
		d.ellipse([px + 16, py - 7, px + 26, py + 7], fill=inten)


def mano(d, t):
	c = t / 2
	d.ellipse([c - 40, c - 20, c + 40, c + 60], fill=255)
	for k, (dx, largo) in enumerate(((-36, 70), (-14, 95), (10, 100), (32, 85))):
		d.line([c + dx, c, c + dx * 1.15, c - largo], fill=255, width=20)
	d.line([c - 40, c + 30, c - 85, c - 5], fill=255, width=20)
	for i in range(5):
		x0 = c + random.uniform(-30, 30)
		d.line([x0, c + 50, x0 + random.uniform(-3, 3), c + 50 + random.uniform(30, 90)], fill=230, width=5)


def agua(d, t):
	c = t / 2
	for i in range(18):
		rad = random.uniform(t * 0.1, t * 0.25)
		px, py = c + random.uniform(-t * 0.15, t * 0.15), c + random.uniform(-t * 0.15, t * 0.15)
		d.ellipse([px - rad, py - rad, px + rad, py + rad], fill=random.randint(90, 160))


mancha("sangre_charco", charco)
mancha("sangre_salpicadura", salpicadura, desenfoque=1.0)
mancha("sangre_arrastre", arrastre, 512, 2.0)
mancha("sangre_huellas", huellas, 512, 1.5)
mancha("sangre_mano", mano)
mancha("mancha_agua", agua, 256, 8.0)
print("texturas listas")
