class_name Minimapa
extends Panel

# Feedback A5 y A6 (Navegación): minimapa arquitectónico que se va descubriendo con
# línea de visión mientras el zombi explora el piso. Muestra:
#  - salas, muros y huecos de puertas descubiertos (niebla de guerra en 3 estados);
#  - iconos: jugador (flecha + cono), humanos (color según estado A1), comida y
#    escalera de servicio (visible en rojo al descubrirla y siempre en verde al abrir).

const TAM_CELDA = 0.75
const RADIO_REVELAR = 7.5
const RADIO_SENTIR_HUMANO = 4.0

const COLOR_FONDO = Color(0.11, 0.114, 0.125, 0.88)
const COLOR_MARCO_HUD = Color(0.831, 0.639, 0.451, 0.72)
const COLOR_SUELO = Color(0.20, 0.22, 0.25, 1.0)
const COLOR_MURO = Color(0.66, 0.64, 0.58, 1.0)
const COLOR_PUERTA = Color(0.95, 0.87, 0.66, 0.95)
const COLOR_JUGADOR = Color(0.55, 0.90, 0.34, 1.0)
const COLOR_COMIDA = Color(0.831, 0.639, 0.451, 1.0)
const COLOR_SALIDA_CERRADA = Color(0.80, 0.18, 0.16, 1.0)
const COLOR_SALIDA_ABIERTA = Color(0.20, 0.94, 0.40, 1.0)
const COLOR_HUESO = Color(0.949, 0.929, 0.894, 0.92)
const COLOR_BORDE = Color(0.04, 0.04, 0.05, 0.95)

var jugador: Node3D = null
var partida: Node = null
var bounds: Rect2 = Rect2(-13, -10, 26, 20)
var suelos: Array[Rect2] = []
var muros: Array[Rect2] = []
var puertas: Array = []

var cols: int = 1
var filas: int = 1
var celdas_muro: PackedByteArray = PackedByteArray()
var celdas_suelo: PackedByteArray = PackedByteArray()
var estado_celda: PackedByteArray = PackedByteArray() # 0 oculta, 1 explorada, 2 visible ahora
var total_suelo: int = 1
var exploradas: int = 0
var img_niebla: Image = null
var tex_niebla: ImageTexture = null
var ultima_pos_revelar: Vector2 = Vector2(INF, INF)
var cargado: bool = false
var pulso: float = 0.0

var cab: HBoxContainer = null
var etiqueta_titulo: Label = null
var etiqueta_pct: Label = null
var lienzo: _LienzoMinimapa = null
var fila_leyenda: HBoxContainer = null
var ultimo_modo_ventana: int = -1
var ultimo_tam_ventana: Vector2i = Vector2i.ZERO
var ultimo_tam_hud: Vector2 = Vector2.ZERO
var ultimo_compacto: bool = false
var ultimo_margen_inf: float = 16.0
var ultimo_alto_arriba: float = 108.0
var ultimo_ancho_der: float = 460.0

func _ready():
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = false
	var estilo = StyleBoxFlat.new()
	estilo.bg_color = COLOR_FONDO
	estilo.border_width_left = 1
	estilo.border_width_right = 1
	estilo.border_width_bottom = 1
	estilo.border_width_top = 3
	estilo.border_color = COLOR_MARCO_HUD
	estilo.corner_radius_top_left = 20
	estilo.corner_radius_top_right = 10
	estilo.corner_radius_bottom_right = 20
	estilo.corner_radius_bottom_left = 8
	estilo.shadow_color = Color(0, 0, 0, 0.35)
	estilo.shadow_size = 8
	estilo.shadow_offset = Vector2(0, 3)
	estilo.anti_aliasing_size = 0.8
	add_theme_stylebox_override("panel", estilo)

	var margen = MarginContainer.new()
	margen.set_anchors_preset(Control.PRESET_FULL_RECT)
	margen.add_theme_constant_override("margin_left", 10)
	margen.add_theme_constant_override("margin_right", 10)
	margen.add_theme_constant_override("margin_top", 6)
	margen.add_theme_constant_override("margin_bottom", 6)
	margen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(margen)

	var vbox = VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 3)
	margen.add_child(vbox)

	cab = HBoxContainer.new()
	cab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(cab)

	etiqueta_titulo = Label.new()
	etiqueta_titulo.text = "MAPA"
	etiqueta_titulo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	etiqueta_titulo.add_theme_font_size_override("font_size", 13)
	etiqueta_titulo.add_theme_color_override("font_color", COLOR_HUESO)
	etiqueta_titulo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cab.add_child(etiqueta_titulo)

	etiqueta_pct = Label.new()
	etiqueta_pct.text = "0 %"
	etiqueta_pct.add_theme_font_size_override("font_size", 12)
	etiqueta_pct.add_theme_color_override("font_color", Color(COLOR_MARCO_HUD, 0.92))
	etiqueta_pct.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cab.add_child(etiqueta_pct)

	lienzo = _LienzoMinimapa.new()
	lienzo.dueno = self
	lienzo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lienzo.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lienzo.clip_contents = true
	lienzo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(lienzo)

	fila_leyenda = _crear_leyenda()
	vbox.add_child(fila_leyenda)

	call_deferred("cargar_mapa")

func _crear_leyenda() -> HBoxContainer:
	var h = HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 8)
	var items = [
		[COLOR_JUGADOR, "Tú"],
		[Color(0.95, 0.22, 0.22), "Hum."],
		[COLOR_COMIDA, "Comida"],
		[COLOR_SALIDA_ABIERTA, "Esc."],
	]
	for it in items:
		var par = HBoxContainer.new()
		par.mouse_filter = Control.MOUSE_FILTER_IGNORE
		par.add_theme_constant_override("separation", 3)
		var punto = ColorRect.new()
		punto.color = it[0]
		punto.custom_minimum_size = Vector2(7, 7)
		punto.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		punto.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var lbl = Label.new()
		lbl.text = it[1]
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.add_theme_color_override("font_color", Color(COLOR_HUESO, 0.72))
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		par.add_child(punto)
		par.add_child(lbl)
		h.add_child(par)
	return h

func es_pantalla_completa() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	var modo = DisplayServer.window_get_mode()
	return modo == DisplayServer.WINDOW_MODE_FULLSCREEN or modo == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN

# Escala el minimapa en proporción al área del HUD, al modo ventana/pantalla completa
# y a la proporción real del piso actual, evitando chocar con las demás barras del HUD.
func ajustar_tamano(tam_hud: Vector2, compacto: bool, margen_inferior: float = 16.0,
		alto_arriba: float = 108.0, ancho_derecha: float = 460.0):
	if lienzo == null or tam_hud.x <= 0.0 or tam_hud.y <= 0.0:
		return
	ultimo_tam_hud = tam_hud
	ultimo_compacto = compacto
	ultimo_margen_inf = margen_inferior
	ultimo_alto_arriba = alto_arriba
	ultimo_ancho_der = ancho_derecha
	if DisplayServer.get_name() != "headless":
		ultimo_modo_ventana = DisplayServer.window_get_mode()
		ultimo_tam_ventana = DisplayServer.window_get_size()

	var completa = es_pantalla_completa()
	var ventana_chica = not completa and ultimo_tam_ventana.x > 0 and ultimo_tam_ventana.x < 960
	var mostrar_leyenda = not compacto and not ventana_chica
	if fila_leyenda != null:
		fila_leyenda.visible = mostrar_leyenda

	var cab_h = maxf(cab.get_combined_minimum_size().y if cab != null else 18.0, 16.0)
	var ley_h = (maxf(fila_leyenda.get_combined_minimum_size().y, 14.0) + 3.0) if mostrar_leyenda else 0.0
	var extra_w = 20.0
	var extra_h = 12.0 + cab_h + 3.0 + ley_h

	var relacion = clampf(bounds.size.x / maxf(bounds.size.y, 1.0), 1.05, 1.65)
	var frac_w = 0.20 if completa else (0.145 if (compacto or ventana_chica) else 0.16)
	var frac_h = 0.25 if completa else (0.18 if (compacto or ventana_chica) else 0.205)
	var min_w = 156.0 if completa else 120.0
	var max_pref_w = 290.0 if completa else 215.0

	var obj_w = clampf(tam_hud.x * frac_w, min_w, max_pref_w)
	var obj_h = minf(obj_w / relacion, tam_hud.y * frac_h)
	obj_w = obj_h * relacion

	var max_w = maxf(108.0, tam_hud.x - ancho_derecha - 48.0 - extra_w)
	var max_h = maxf(76.0, tam_hud.y - alto_arriba - margen_inferior - 24.0 - extra_h)
	var factor = minf(1.0, minf(max_w / maxf(obj_w, 1.0), max_h / maxf(obj_h, 1.0)))
	var ancho_c = roundf(obj_w * factor)
	var alto_c = roundf(obj_h * factor)

	var panel_w = ancho_c + extra_w
	var panel_h = roundf(alto_c + extra_h)
	anchor_left = 0.0
	anchor_right = 0.0
	anchor_top = 1.0
	anchor_bottom = 1.0
	grow_horizontal = Control.GROW_DIRECTION_END
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	custom_minimum_size = Vector2(panel_w, panel_h)
	offset_left = 16.0
	offset_right = 16.0 + panel_w
	offset_bottom = -margen_inferior
	offset_top = -margen_inferior - panel_h
	size = Vector2(panel_w, panel_h)
	lienzo.queue_redraw()

func cargar_mapa():
	jugador = get_tree().get_first_node_in_group("jugador")
	partida = get_tree().get_first_node_in_group("partida")
	suelos.clear()
	muros.clear()
	puertas.clear()

	var piso = _buscar_piso()
	if piso != null:
		if "numero" in piso:
			etiqueta_titulo.text = "MAPA · P%d" % piso.numero
		var nodo_suelos = piso.get_node_or_null("Mapa/Suelos")
		if nodo_suelos != null:
			for s in nodo_suelos.get_children():
				var r = _rect_de_malla(s)
				if r.size.x > 0.0:
					suelos.append(r)
		var nodo_muros = piso.get_node_or_null("Mapa/Muros")
		if nodo_muros != null:
			for m in nodo_muros.get_children():
				var r = _rect_de_cuerpo(m)
				if r.size.x > 0.0:
					muros.append(r)
		if "puertas_detectadas" in piso:
			puertas = piso.puertas_detectadas
		var suelo_base = _rect_de_cuerpo(piso.get_node_or_null("Suelo"))
		if suelo_base.size.x > 0.0:
			bounds = suelo_base.grow(0.7)
		elif suelos.size() > 0:
			bounds = suelos[0]
			for r in suelos:
				bounds = bounds.merge(r)
			bounds = bounds.grow(0.7)
	else:
		var cam = get_viewport().get_camera_3d()
		if cam != null and "limite_min" in cam and "limite_max" in cam:
			bounds = Rect2(cam.limite_min, cam.limite_max - cam.limite_min).grow(4.0)
			suelos.append(bounds)

	cols = maxi(int(ceil(bounds.size.x / TAM_CELDA)), 4)
	filas = maxi(int(ceil(bounds.size.y / TAM_CELDA)), 4)
	var n = cols * filas
	celdas_muro = PackedByteArray()
	celdas_muro.resize(n)
	celdas_suelo = PackedByteArray()
	celdas_suelo.resize(n)
	estado_celda = PackedByteArray()
	estado_celda.resize(n)

	for r in suelos:
		_pintar_rect_grid(celdas_suelo, r, 0.0)
	for r in muros:
		_pintar_rect_grid(celdas_muro, r, 0.02)

	total_suelo = 0
	for i in n:
		if celdas_suelo[i] == 1 and celdas_muro[i] == 0:
			total_suelo += 1
	total_suelo = maxi(total_suelo, 1)
	exploradas = 0

	img_niebla = Image.create(cols, filas, false, Image.FORMAT_RGBA8)
	img_niebla.fill(Color(0.03, 0.035, 0.045, 0.96))
	tex_niebla = ImageTexture.create_from_image(img_niebla)
	ultima_pos_revelar = Vector2(INF, INF)
	cargado = true
	if ultimo_tam_hud.x > 0.0:
		ajustar_tamano(ultimo_tam_hud, ultimo_compacto, ultimo_margen_inf, ultimo_alto_arriba, ultimo_ancho_der)
	elif get_parent() is Control:
		ajustar_tamano(get_parent().size, false)
	if jugador != null:
		revelar_desde(Vector2(jugador.global_position.x, jugador.global_position.z))

func _buscar_piso() -> Node:
	var actual = get_tree().current_scene
	if actual == null:
		return null
	var edificio = actual.get_node_or_null("Edificio")
	if edificio != null and "piso" in edificio and edificio.piso != null:
		return edificio.piso
	return null

func _rect_de_malla(nodo: Node) -> Rect2:
	if nodo is MeshInstance3D and nodo.mesh is BoxMesh:
		var p = nodo.global_position
		var s = nodo.mesh.size * nodo.scale
		return Rect2(p.x - s.x * 0.5, p.z - s.z * 0.5, s.x, s.z)
	return Rect2()

func _rect_de_cuerpo(nodo: Node) -> Rect2:
	if nodo == null or not (nodo is Node3D):
		return Rect2()
	for hijo in nodo.get_children():
		if hijo is MeshInstance3D and hijo.mesh is BoxMesh:
			var p = hijo.global_position
			var s = hijo.mesh.size * hijo.scale * nodo.scale
			return Rect2(p.x - s.x * 0.5, p.z - s.z * 0.5, s.x, s.z)
	return Rect2()

func _pintar_rect_grid(grid: PackedByteArray, r: Rect2, margen: float):
	var x0 = clampi(int(floor((r.position.x - margen - bounds.position.x) / TAM_CELDA)), 0, cols - 1)
	var x1 = clampi(int(floor((r.end.x + margen - bounds.position.x) / TAM_CELDA)), 0, cols - 1)
	var y0 = clampi(int(floor((r.position.y - margen - bounds.position.y) / TAM_CELDA)), 0, filas - 1)
	var y1 = clampi(int(floor((r.end.y + margen - bounds.position.y) / TAM_CELDA)), 0, filas - 1)
	for y in range(y0, y1 + 1):
		var base = y * cols
		for x in range(x0, x1 + 1):
			grid[base + x] = 1

func _process(delta):
	pulso += delta
	if DisplayServer.get_name() != "headless":
		var modo = DisplayServer.window_get_mode()
		var tam_v = DisplayServer.window_get_size()
		var tam_p = get_parent().size if get_parent() is Control else ultimo_tam_hud
		if modo != ultimo_modo_ventana or tam_v != ultimo_tam_ventana or tam_p != ultimo_tam_hud:
			ajustar_tamano(tam_p, ultimo_compacto, ultimo_margen_inf, ultimo_alto_arriba, ultimo_ancho_der)
	if not cargado:
		return
	if jugador == null or not is_instance_valid(jugador):
		jugador = get_tree().get_first_node_in_group("jugador")
		return
	if partida == null or not is_instance_valid(partida):
		partida = get_tree().get_first_node_in_group("partida")
	var pos = Vector2(jugador.global_position.x, jugador.global_position.z)
	if pos.distance_squared_to(ultima_pos_revelar) >= 0.06:
		revelar_desde(pos)
	lienzo.queue_redraw()

func revelar_desde(pos: Vector2):
	ultima_pos_revelar = pos
	var n = cols * filas
	for i in n:
		if estado_celda[i] == 2:
			estado_celda[i] = 1
			var cx = i % cols
			var cy = i / cols
			img_niebla.set_pixel(cx, cy, Color(0.03, 0.035, 0.045, 0.44))

	var ox = int(floor((pos.x - bounds.position.x) / TAM_CELDA))
	var oy = int(floor((pos.y - bounds.position.y) / TAM_CELDA))
	var radio_c = int(ceil(RADIO_REVELAR / TAM_CELDA))
	var radio2 = radio_c * radio_c
	var x0 = clampi(ox - radio_c, 0, cols - 1)
	var x1 = clampi(ox + radio_c, 0, cols - 1)
	var y0 = clampi(oy - radio_c, 0, filas - 1)
	var y1 = clampi(oy + radio_c, 0, filas - 1)

	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var dx = x - ox
			var dy = y - oy
			if dx * dx + dy * dy > radio2:
				continue
			if _linea_visible(ox, oy, x, y):
				var idx = y * cols + x
				if estado_celda[idx] == 0 and celdas_suelo[idx] == 1 and celdas_muro[idx] == 0:
					exploradas += 1
				estado_celda[idx] = 2
				img_niebla.set_pixel(x, y, Color(0.0, 0.0, 0.0, 0.0))

	tex_niebla.update(img_niebla)
	var pct = clampi(int(round(float(exploradas) * 100.0 / total_suelo)), 0, 100)
	etiqueta_pct.text = "%d %%" % pct

# Permite ver la cara del muro que bloquea la vista, pero no detrás de él.
func _linea_visible(x0: int, y0: int, x1: int, y1: int) -> bool:
	var dx = x1 - x0
	var dy = y1 - y0
	var pasos = maxi(absi(dx), absi(dy))
	if pasos <= 1:
		return true
	var sx = float(dx) / pasos
	var sy = float(dy) / pasos
	var fx = float(x0) + 0.5
	var fy = float(y0) + 0.5
	for i in range(1, pasos):
		fx += sx
		fy += sy
		var cx = int(floor(fx))
		var cy = int(floor(fy))
		if cx < 0 or cx >= cols or cy < 0 or cy >= filas:
			return false
		if celdas_muro[cy * cols + cx] == 1:
			return false
	return true

func visibilidad_en(pos: Vector3) -> int:
	if not cargado:
		return 0
	var cx = int(floor((pos.x - bounds.position.x) / TAM_CELDA))
	var cy = int(floor((pos.z - bounds.position.y) / TAM_CELDA))
	if cx < 0 or cx >= cols or cy < 0 or cy >= filas:
		return 0
	return estado_celda[cy * cols + cx]

func _dibujar(c: Control):
	var tam = c.size
	c.draw_rect(Rect2(Vector2.ZERO, tam), Color(0.03, 0.035, 0.045, 1.0))
	if not cargado:
		return
	var pad = 5.0
	var esc = minf((tam.x - pad * 2.0) / maxf(bounds.size.x, 1.0), (tam.y - pad * 2.0) / maxf(bounds.size.y, 1.0))
	var origen = (tam - bounds.size * esc) * 0.5

	# 1. Salas descubribles.
	for r in suelos:
		var p = origen + (r.position - bounds.position) * esc
		c.draw_rect(Rect2(p, r.size * esc), COLOR_SUELO)

	# 2. Muros.
	for r in muros:
		var p = origen + (r.position - bounds.position) * esc
		var s = Vector2(maxf(r.size.x * esc, 1.8), maxf(r.size.y * esc, 1.8))
		c.draw_rect(Rect2(p, s), COLOR_MURO)

	# 3. Puertas y entradas marcadas en tono hueso cálido.
	for pt in puertas:
		var centro = origen + (Vector2(pt.pos.x, pt.pos.z) - bounds.position) * esc
		var mitad = pt.ancho * 0.5 * esc
		if pt.horizontal:
			c.draw_line(centro - Vector2(mitad, 0), centro + Vector2(mitad, 0), COLOR_PUERTA, 2.0)
		else:
			c.draw_line(centro - Vector2(0, mitad), centro + Vector2(0, mitad), COLOR_PUERTA, 2.0)

	# 4. Capa de niebla de guerra (oculta lo no explorado y atenúa lo ya visitado).
	if tex_niebla != null:
		c.draw_texture_rect(tex_niebla, Rect2(origen, bounds.size * esc), false)

	var onda = 0.5 + 0.5 * sin(pulso * 5.5)

	# 5. Iconos de comida (visibles una vez explorada su sala, o con mutación Olfato).
	var tiene_olfato = Mutaciones.tiene("Olfato")
	for a in get_tree().get_nodes_in_group("alimentos"):
		if not is_instance_valid(a):
			continue
		var vis = visibilidad_en(a.global_position)
		if vis == 0 and not tiene_olfato:
			continue
		var p = origen + (Vector2(a.global_position.x, a.global_position.z) - bounds.position) * esc
		var col: Color = a.color if "color" in a else COLOR_COMIDA
		if vis == 0:
			col.a = 0.5 + 0.25 * onda
		elif vis == 1:
			col.a = 0.82
		var es_cerebro = "pausa_descomposicion" in a and a.pausa_descomposicion > 0.0
		var rad = 4.6 if es_cerebro else 3.4
		var rombo = PackedVector2Array([
			p + Vector2(0, -rad), p + Vector2(rad, 0),
			p + Vector2(0, rad), p + Vector2(-rad, 0),
		])
		c.draw_colored_polygon(rombo, col)
		rombo.append(rombo[0])
		c.draw_polyline(rombo, COLOR_BORDE, 1.1)

	# 6. Icono de escalera de servicio (salida).
	var salida = get_tree().get_first_node_in_group("salida")
	if salida != null and is_instance_valid(salida):
		var abierta = partida != null and partida.abierta
		var tarde = partida != null and partida.tarde
		var vis_s = visibilidad_en(salida.global_position)
		if vis_s >= 1 or abierta or tarde:
			var ps = origen + (Vector2(salida.global_position.x, salida.global_position.z) - bounds.position) * esc
			var col_s = COLOR_SALIDA_ABIERTA if abierta else COLOR_SALIDA_CERRADA
			if abierta or tarde:
				c.draw_arc(ps, 8.5 + 3.0 * onda, 0.0, TAU, 20, Color(col_s, 0.7 - 0.35 * onda), 1.8)
			_dibujar_escalera(c, ps, col_s, not abierta)

	# 7. Iconos de humanos (color sincronizado con estado visual A1).
	for h in get_tree().get_nodes_in_group("humanos"):
		if not is_instance_valid(h) or not h.visible:
			continue
		var ev = h.estado_visual() if h.has_method("estado_visual") else "tranquilo"
		var vis_h = visibilidad_en(h.global_position)
		var cerca = jugador != null and Vector2(h.global_position.x - jugador.global_position.x,
			h.global_position.z - jugador.global_position.z).length() <= RADIO_SENTIR_HUMANO
		if vis_h < 2 and not cerca and ev != "alerta" and ev != "aturdido" and ev != "comible":
			continue
		var ph = origen + (Vector2(h.global_position.x, h.global_position.z) - bounds.position) * esc
		var col_h = Color(0.84, 0.42, 0.42)
		match ev:
			"comible":
				col_h = Color(0.18, 0.96, 0.36)
			"aturdido":
				col_h = Color(1.0, 0.86, 0.16)
			"alerta":
				col_h = Color(0.98, 0.16, 0.16)
			"buscando":
				col_h = Color(0.94, 0.56, 0.18)
		var es_cazador = h.has_signal("aparecio")
		var rad_h = 5.0 if es_cazador else 3.6
		if es_cazador:
			c.draw_arc(ph, rad_h + 2.5 + 1.5 * onda, 0.0, TAU, 16, Color(col_h, 0.8), 1.5)
		c.draw_circle(ph, rad_h + 1.0, COLOR_BORDE)
		c.draw_circle(ph, rad_h, col_h)

	# 8. Icono del jugador (cono tenue + flecha direccional).
	if jugador != null and is_instance_valid(jugador):
		var pj_p = origen + (Vector2(jugador.global_position.x, jugador.global_position.z) - bounds.position) * esc
		var frente3 = -jugador.global_transform.basis.z
		var dir = Vector2(frente3.x, frente3.z)
		var ang = dir.angle() if dir.length() > 0.01 else -PI * 0.5
		var cono_r = 16.0
		var cono = PackedVector2Array([
			pj_p,
			pj_p + Vector2.from_angle(ang - 0.48) * cono_r,
			pj_p + Vector2.from_angle(ang) * (cono_r + 2.0),
			pj_p + Vector2.from_angle(ang + 0.48) * cono_r,
		])
		c.draw_colored_polygon(cono, Color(COLOR_JUGADOR, 0.22))
		var flecha = PackedVector2Array([
			pj_p + Vector2.from_angle(ang) * 6.5,
			pj_p + Vector2.from_angle(ang + 2.35) * 5.0,
			pj_p + Vector2.from_angle(ang + PI) * 2.2,
			pj_p + Vector2.from_angle(ang - 2.35) * 5.0,
		])
		c.draw_colored_polygon(flecha, COLOR_JUGADOR)
		flecha.append(flecha[0])
		c.draw_polyline(flecha, COLOR_BORDE, 1.3)

func _dibujar_escalera(c: Control, centro: Vector2, color: Color, bloqueada: bool):
	var caja = Rect2(centro - Vector2(6.5, 6.5), Vector2(13, 13))
	c.draw_rect(caja, COLOR_BORDE)
	c.draw_rect(caja.grow(-1.0), Color(color, 0.28))
	c.draw_rect(caja, color, false, 1.5)
	# Escalones en forma de Z escalonada.
	var pts = PackedVector2Array([
		centro + Vector2(-4.2, 4.0),
		centro + Vector2(-1.4, 4.0),
		centro + Vector2(-1.4, 1.3),
		centro + Vector2(1.4, 1.3),
		centro + Vector2(1.4, -1.4),
		centro + Vector2(4.2, -1.4),
		centro + Vector2(4.2, -4.0),
	])
	c.draw_polyline(pts, color, 1.8)
	if bloqueada:
		c.draw_line(centro + Vector2(-4.5, -4.5), centro + Vector2(4.5, 4.5), Color(1.0, 0.82, 0.25), 1.4)

class _LienzoMinimapa extends Control:
	var dueno: Minimapa = null
	func _draw():
		if dueno != null:
			dueno._dibujar(self)
