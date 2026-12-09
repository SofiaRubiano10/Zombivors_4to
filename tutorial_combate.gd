class_name TutorialCombate
extends PanelContainer

# Feedback A8: tutorial corto al inicio (embestir -> aturdir -> comer).
# Se muestra en el Piso 1 hasta completar los 3 pasos o pulsar "OMITIR".

const COLOR_FONDO = Color(0.07, 0.078, 0.09, 0.88)
const COLOR_HUESO = Color(0.949, 0.929, 0.894)
const COLOR_ACTIVO = Color(1.0, 0.86, 0.24)
const COLOR_HECHO = Color(0.45, 0.88, 0.42)
const COLOR_BORDE = Color(0.831, 0.639, 0.451, 0.65)

static var terminado: bool = false

var paso_embestir: bool = false
var paso_aturdir: bool = false
var paso_comer: bool = false
var cerrando: bool = false

var filas: Array[Label] = []
var pie_estado: Label = null

func _ready():
	if terminado or Partida.zona != 1:
		visible = false
		queue_free()
		return
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	offset_left = 16.0
	offset_top = 112.0
	custom_minimum_size = Vector2(276, 0)

	var estilo = StyleBoxFlat.new()
	estilo.bg_color = COLOR_FONDO
	estilo.set_border_width_all(2)
	estilo.border_color = COLOR_BORDE
	estilo.corner_radius_top_left = 14
	estilo.corner_radius_top_right = 8
	estilo.corner_radius_bottom_right = 14
	estilo.corner_radius_bottom_left = 8
	estilo.content_margin_left = 12
	estilo.content_margin_right = 12
	estilo.content_margin_top = 9
	estilo.content_margin_bottom = 9
	estilo.shadow_color = Color(0, 0, 0, 0.4)
	estilo.shadow_size = 8
	add_theme_stylebox_override("panel", estilo)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	add_child(vbox)

	var cab = HBoxContainer.new()
	vbox.add_child(cab)

	var titulo = Label.new()
	titulo.text = "GUÍA RÁPIDA · COMBATE"
	titulo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titulo.add_theme_font_size_override("font_size", 14)
	titulo.add_theme_color_override("font_color", Color("#D4A373"))
	cab.add_child(titulo)

	var omitir = Button.new()
	omitir.text = "OMITIR"
	omitir.focus_mode = Control.FOCUS_NONE
	omitir.add_theme_font_size_override("font_size", 11)
	omitir.add_theme_color_override("font_color", Color(COLOR_HUESO, 0.72))
	var st_btn = StyleBoxFlat.new()
	st_btn.bg_color = Color(0.18, 0.19, 0.22, 0.85)
	st_btn.set_corner_radius_all(4)
	st_btn.content_margin_left = 6
	st_btn.content_margin_right = 6
	st_btn.content_margin_top = 1
	st_btn.content_margin_bottom = 1
	omitir.add_theme_stylebox_override("normal", st_btn)
	omitir.pressed.connect(descartar)
	cab.add_child(omitir)

	for _i in 3:
		var lbl = Label.new()
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.custom_minimum_size.x = 252.0
		lbl.add_theme_font_size_override("font_size", 14)
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(lbl)
		filas.append(lbl)

	var sep = ColorRect.new()
	sep.color = Color(COLOR_HUESO, 0.15)
	sep.custom_minimum_size = Vector2(0, 1)
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(sep)

	pie_estado = _leyenda_colores()
	vbox.add_child(pie_estado)

	var ctrl = get_node_or_null("/root/Controles")
	if ctrl != null:
		ctrl.cambiaron.connect(refrescar)
	refrescar()
	call_deferred("_conectar")

func _leyenda_colores() -> Label:
	var lbl = Label.new()
	lbl.text = "Rojo: te vio · Amarillo: aturdido · Verde: comer"
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", Color(COLOR_HUESO, 0.65))
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lbl

func _conectar():
	var pj = get_tree().get_first_node_in_group("jugador")
	if pj != null:
		var emb = pj.get_node_or_null("Embestida")
		if emb != null:
			if emb.has_signal("iniciada"):
				emb.iniciada.connect(marcar_embestir)
			if emb.has_signal("choco"):
				emb.choco.connect(func(_p): marcar_aturdir())
	for h in get_tree().get_nodes_in_group("humanos"):
		conectar_humano(h)
	for c in get_tree().get_nodes_in_group("cazador"):
		conectar_humano(c)

func conectar_humano(h: Node):
	if not is_instance_valid(h) or h.has_meta("tuto_conectado"):
		return
	h.set_meta("tuto_conectado", true)
	if h.has_signal("aturdido_signal"):
		h.aturdido_signal.connect(marcar_aturdir)
	if h.has_signal("devorado_signal"):
		h.devorado_signal.connect(marcar_comer)

func marcar_embestir():
	if cerrando or paso_embestir:
		return
	paso_embestir = true
	refrescar()

func marcar_aturdir():
	if cerrando:
		return
	paso_embestir = true
	paso_aturdir = true
	refrescar()

func marcar_comer():
	if cerrando:
		return
	paso_embestir = true
	paso_aturdir = true
	paso_comer = true
	refrescar()
	completar()

func refrescar():
	if filas.size() < 3:
		return
	var ctrl = get_node_or_null("/root/Controles")
	var k_emb = ctrl.nombre_combo("embestir") if ctrl != null else "CLIC IZQ. / J"
	var k_com = ctrl.nombre_combo("interactuar") if ctrl != null else "CLIC DER. / E"
	var datos = [
		[paso_embestir, "1. Embestir: pulsa %s" % k_emb],
		[paso_aturdir, "2. Aturdir: choca contra un humano"],
		[paso_comer, "3. Comer: en verde, mantén %s" % k_com],
	]
	var actual = 0 if not paso_embestir else (1 if not paso_aturdir else (2 if not paso_comer else 3))
	for i in 3:
		var hecho: bool = datos[i][0]
		var prefijo = "✓ " if hecho else ("▸ " if i == actual else "  ")
		filas[i].text = prefijo + datos[i][1]
		var col = COLOR_HECHO if hecho else (COLOR_ACTIVO if i == actual else Color(COLOR_HUESO, 0.58))
		filas[i].add_theme_color_override("font_color", col)
	size = Vector2(276.0, 0.0)
	reset_size()
	reset_size.call_deferred()

func completar():
	cerrando = true
	terminado = true
	if pie_estado != null:
		pie_estado.text = "¡Listo! Embestir → aturdir → comer."
		pie_estado.add_theme_color_override("font_color", COLOR_HECHO)
	var tw = create_tween()
	tw.tween_interval(2.4)
	tw.tween_property(self, "modulate:a", 0.0, 0.45)
	tw.tween_callback(queue_free)

func descartar():
	if cerrando:
		return
	cerrando = true
	terminado = true
	queue_free()
