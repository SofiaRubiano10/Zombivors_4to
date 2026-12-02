extends Node3D

# Menú de inicio: lo primero que se ve al abrir el juego (project.godot -> main_scene).
# Detrás hay una escena 3D en vivo: el zombi respira en un rincón de la oficina con
# un tubo fluorescente que falla, y encima va la misma vista de zombi que en la
# partida (vista_zombi.gd). La interfaz se arma aquí por código:
#  - JUGAR: empieza una run nueva en el Piso 1 (el zombi muerde y se funde a negro).
#  - SELECCIONAR PISO: tarjetas de los 5 pisos; se puede empezar en los ya
#    alcanzados (el 1 siempre; los demás al pasar el anterior: Partida.piso_alcanzado).
#  - CONTROLES: todas las teclas; cada una se cambia haciendo clic y pulsando otra
#    (se guardan con el autoload Controles, controles.gd).
#  - CONFIGURACIÓN: por ahora solo avisa que está en desarrollo.
#  - SALIR: cierra el juego.
# Se maneja con ratón, teclado (flechas, Enter, Escape) o mando.

const PARTIDA = "res://main.tscn"
const HUESO = Color(0.949, 0.929, 0.894)
const SANGRE = Color(0.78, 0.12, 0.1)
const SANGRE_OSCURA = Color(0.42, 0.04, 0.05)
const FONDO = Color(0.07, 0.075, 0.085)
const TITULO = preload("res://ui/fuentes/Creepster-Regular.ttf")
const GRUESA = preload("res://ui/fuentes/BarlowCondensed-ExtraBold.ttf")
const NORMAL = preload("res://ui/fuentes/BarlowCondensed-Bold.ttf")
const ZONA = preload("res://zona.gd")

# Lo que se cuenta de cada piso en su tarjeta (los números de enemigos y tiempo
# salen de zona.gd, así no se desincronizan).
const PISOS = [
	{"nombre": "La recepción", "salas": 5},
	{"nombre": "Oficinas", "salas": 7},
	{"nombre": "El piso viejo", "salas": 8},
	{"nombre": "Los servidores", "salas": 13},
	{"nombre": "Gerencia", "salas": 17},
]

@onready var luz_tubo: SpotLight3D = $LuzTubo
@onready var tubo: MeshInstance3D = $Tubo
@onready var modelo = $Zombi
@onready var camara: Camera3D = $Camera3D

var raiz: Control
var columna: VBoxContainer
var titulo: Label
var panel_pisos: Control
var panel_config: Control
var panel_controles: Control
# Botón de tecla que espera una tecla nueva (null si ninguno) y lo que cambia.
var esperando: Button = null
var esperando_accion = ""
var esperando_indice = 0
var botones_tecla = []
var nota_controles: Label
var lema: Label
var hueco: Control
var pie: Label
var cortina: ColorRect
var latido: AudioStreamPlayer
var vista: Node = null
var empezando = false
var reloj_tubo = 0.0
var tubo_encendido = 1.0
var t = 0.0
var camara_base: Transform3D

func _ready():
	get_tree().paused = false
	camara_base = camara.transform
	latido = AudioStreamPlayer.new()
	latido.stream = Sonidos.latido()
	latido.volume_db = -16.0
	add_child(latido)
	vista = load("res://vista_zombi.gd").new()
	vista.layer = 0
	vista.grano = 0.07
	add_child(vista)
	armar_interfaz()
	mostrar(columna)
	# Entra desde negro.
	cortina.color.a = 1.0
	create_tween().tween_property(cortina, "color:a", 0.0, 1.2)

func _process(delta):
	t += delta
	parpadear(delta)
	# La cámara respira: se mece un poco, nunca está quieta del todo.
	var mece = Vector3(sin(t * 0.35) * 0.08, sin(t * 0.5) * 0.04, 0.0)
	camara.transform = camara_base.translated_local(mece)
	# El título late despacio, como un corazón en reposo.
	var golpe = Pulso.forma_latido(fmod(t, 1.15), 0.17)
	titulo.scale = Vector2.ONE * (1.0 + 0.025 * golpe)
	titulo.pivot_offset = titulo.size * 0.5

# Tubo fluorescente que falla: tramos encendido largos y apagones cortos.
func parpadear(delta):
	reloj_tubo -= delta
	if reloj_tubo <= 0.0:
		if tubo_encendido > 0.5 and randf() < 0.55:
			tubo_encendido = randf_range(0.0, 0.2)
			reloj_tubo = randf_range(0.04, 0.2)
		else:
			tubo_encendido = randf_range(0.75, 1.0)
			reloj_tubo = randf_range(0.1, 1.6)
	luz_tubo.light_energy = 9.0 * tubo_encendido
	var m = tubo.get_active_material(0)
	if m is StandardMaterial3D:
		m.emission_energy_multiplier = 2.5 * tubo_encendido

# Esperando una tecla nueva: la primera que se pulse se queda (Esc cancela).
func _input(evento):
	if esperando == null or not (evento is InputEventKey) or not evento.pressed or evento.echo:
		return
	get_viewport().set_input_as_handled()
	if evento.physical_keycode == KEY_ESCAPE:
		nota_controles.text = "Cancelado."
	else:
		var quitada = Controles.cambiar(esperando_accion, esperando_indice, evento.physical_keycode)
		nota_controles.text = "Listo." if quitada == "" else "Esa tecla era de «%s»: ahora no tiene esa tecla." % quitada
	var b = esperando
	esperando = null
	refrescar_teclas()
	b.grab_focus()

func _unhandled_input(evento):
	if evento.is_action_pressed("ui_cancel") and not columna.visible and not empezando and esperando == null:
		get_viewport().set_input_as_handled()
		volver()

# ------------------------------------------------------------------ interfaz

func armar_interfaz():
	var capa = CanvasLayer.new()
	capa.layer = 1
	add_child(capa)
	raiz = Control.new()
	raiz.set_anchors_preset(Control.PRESET_FULL_RECT)
	raiz.theme = load("res://ui/tema_flat.tres")
	capa.add_child(raiz)
	# Sombra a la izquierda: el texto se lee sobre la escena.
	var sombra = TextureRect.new()
	var grad = Gradient.new()
	grad.set_color(0, Color(0, 0, 0, 0.88))
	grad.set_color(1, Color(0, 0, 0, 0.0))
	var tex = GradientTexture2D.new()
	tex.gradient = grad
	tex.fill_to = Vector2(1, 0)
	sombra.texture = tex
	sombra.stretch_mode = TextureRect.STRETCH_SCALE
	sombra.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	sombra.anchor_right = 0.62
	sombra.mouse_filter = Control.MOUSE_FILTER_IGNORE
	raiz.add_child(sombra)
	var margen = MarginContainer.new()
	margen.set_anchors_preset(Control.PRESET_FULL_RECT)
	for lado in ["left", "right", "top", "bottom"]:
		margen.add_theme_constant_override("margin_" + lado, 64 if lado == "left" else 48)
	raiz.add_child(margen)
	var izquierda = VBoxContainer.new()
	izquierda.add_theme_constant_override("separation", 6)
	izquierda.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	margen.add_child(izquierda)
	titulo = etiqueta("ZOMBIVORS", TITULO, 108, SANGRE)
	titulo.add_theme_color_override("font_outline_color", Color(0.05, 0.0, 0.0))
	titulo.add_theme_constant_override("outline_size", 14)
	titulo.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	titulo.add_theme_constant_override("shadow_offset_y", 8)
	izquierda.add_child(titulo)
	lema = etiqueta("COME.  ESCÓNDETE.  NO TE PUDRAS.", GRUESA, 24, HUESO)
	lema.modulate.a = 0.75
	izquierda.add_child(lema)
	hueco = Control.new()
	hueco.custom_minimum_size = Vector2(0, 24)
	izquierda.add_child(hueco)
	# Las tres vistas ocupan el mismo lugar; se ve una a la vez.
	var pila = Control.new()
	pila.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pila.custom_minimum_size = Vector2(880, 0)
	izquierda.add_child(pila)
	columna = VBoxContainer.new()
	columna.add_theme_constant_override("separation", 6)
	pila.add_child(columna)
	boton_menu(columna, "JUGAR", jugar.bind(1))
	boton_menu(columna, "SELECCIONAR PISO", abrir_pisos)
	boton_menu(columna, "CONTROLES", abrir_controles)
	boton_menu(columna, "CONFIGURACIÓN", abrir_config)
	boton_menu(columna, "SALIR", salir)
	panel_pisos = armar_pisos()
	pila.add_child(panel_pisos)
	panel_config = armar_config()
	pila.add_child(panel_config)
	panel_controles = armar_controles()
	pila.add_child(panel_controles)
	pie = etiqueta("FLECHAS  elegir     ENTER  aceptar     ESC  volver", NORMAL, 18, HUESO)
	pie.modulate.a = 0.5
	izquierda.add_child(pie)
	cortina = ColorRect.new()
	cortina.set_anchors_preset(Control.PRESET_FULL_RECT)
	cortina.color = Color(0, 0, 0, 0)
	cortina.mouse_filter = Control.MOUSE_FILTER_IGNORE
	raiz.add_child(cortina)

func etiqueta(texto, fuente, tam, color):
	var l = Label.new()
	l.text = texto
	l.add_theme_font_override("font", fuente)
	l.add_theme_font_size_override("font_size", tam)
	l.add_theme_color_override("font_color", color)
	return l

# Botón del menú: casi sin fondo; al pasar por encima (o con el foco del teclado)
# aparece una franja de sangre inclinada y el texto se corre a la derecha.
func boton_menu(padre, texto, accion):
	var b = Button.new()
	b.text = texto
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(420, 52)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.add_theme_font_override("font", GRUESA)
	b.add_theme_font_size_override("font_size", 34)
	b.add_theme_color_override("font_color", HUESO)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_focus_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", HUESO)
	var normal = franja(Color(0, 0, 0, 0), Color(SANGRE, 0.55), 4, 16)
	var encima = franja(Color(SANGRE_OSCURA, 0.92), HUESO, 6, 34)
	encima.skew = Vector2(0.22, 0)
	encima.shadow_color = Color(0, 0, 0, 0.5)
	encima.shadow_size = 6
	var pulsado = encima.duplicate()
	pulsado.bg_color = Color(SANGRE, 0.95)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", encima)
	b.add_theme_stylebox_override("focus", encima)
	b.add_theme_stylebox_override("pressed", pulsado)
	b.add_theme_stylebox_override("hover_pressed", pulsado)
	b.pressed.connect(accion)
	b.mouse_entered.connect(b.grab_focus)
	b.focus_entered.connect(sonar)
	padre.add_child(b)
	return b

func franja(fondo, borde, ancho_borde, margen_izq):
	var s = StyleBoxFlat.new()
	s.bg_color = fondo
	s.border_color = borde
	s.border_width_left = ancho_borde
	s.content_margin_left = margen_izq
	s.content_margin_right = 24
	s.content_margin_top = 4
	s.content_margin_bottom = 6
	s.corner_radius_top_right = 6
	s.corner_radius_bottom_right = 6
	return s

func sonar():
	latido.pitch_scale = randf_range(1.3, 1.5)
	latido.play()

# Tarjetas de los 5 pisos: nombre, tamaño, enemigos y tiempo.
func armar_pisos():
	var caja = VBoxContainer.new()
	caja.add_theme_constant_override("separation", 18)
	var cab = etiqueta("ELIGE UN PISO", GRUESA, 34, HUESO)
	caja.add_child(cab)
	var fila = HBoxContainer.new()
	fila.add_theme_constant_override("separation", 12)
	caja.add_child(fila)
	var alcanzado = Partida.piso_alcanzado()
	for i in PISOS.size():
		var z = ZONA.ZONAS[i]
		var b = Button.new()
		b.custom_minimum_size = Vector2(162, 228)
		var abierto = i + 1 <= alcanzado
		if abierto:
			b.text = "PISO %d\n%s\n\n%d salas\n%s\n%s\n%d min" % [i + 1, PISOS[i].nombre, PISOS[i].salas,
				contar(z.humanos, "humano", "humanos"), contar(z.tiradores, "tirador", "tiradores"), floori(z.tarde / 60.0)]
		else:
			# Bloqueado: se abre al pasar el piso anterior.
			b.text = "PISO %d\n???\n\nBLOQUEADO\n\nPasa el piso %d\npara abrirlo" % [i + 1, i]
			b.disabled = true
			b.focus_mode = Control.FOCUS_NONE
			b.mouse_default_cursor_shape = Control.CURSOR_FORBIDDEN
		b.add_theme_font_override("font", NORMAL)
		b.add_theme_font_size_override("font_size", 21)
		b.add_theme_color_override("font_color", HUESO)
		b.add_theme_color_override("font_hover_color", Color.WHITE)
		b.add_theme_color_override("font_focus_color", Color.WHITE)
		b.add_theme_color_override("font_disabled_color", Color(HUESO, 0.35))
		# Cuanto más alto el piso, más rojo el borde: más peligro.
		var peligro = Color(0.45, 0.5, 0.45).lerp(SANGRE, i / 4.0)
		var normal = tarjeta(Color(FONDO, 0.88), Color(peligro, 0.7))
		var encima = tarjeta(Color(SANGRE_OSCURA, 0.95), HUESO)
		var cerrado = tarjeta(Color(0.04, 0.04, 0.05, 0.8), Color(HUESO, 0.12))
		b.add_theme_stylebox_override("normal", normal)
		b.add_theme_stylebox_override("hover", encima)
		b.add_theme_stylebox_override("focus", encima)
		b.add_theme_stylebox_override("pressed", encima)
		b.add_theme_stylebox_override("hover_pressed", encima)
		b.add_theme_stylebox_override("disabled", cerrado)
		if abierto:
			b.pressed.connect(jugar.bind(i + 1))
			b.mouse_entered.connect(b.grab_focus)
			b.focus_entered.connect(sonar)
		fila.add_child(b)
	boton_menu(caja, "VOLVER", volver)
	return caja

# "1 humano", "3 humanos", "sin tiradores".
static func contar(n, uno, varios):
	if n == 0:
		return "sin " + varios
	return "%d %s" % [n, uno if n == 1 else varios]

func tarjeta(fondo, borde):
	var s = StyleBoxFlat.new()
	s.bg_color = fondo
	s.border_color = borde
	s.border_width_bottom = 6
	s.border_width_top = 2
	s.border_width_left = 2
	s.border_width_right = 2
	s.corner_radius_top_left = 4
	s.corner_radius_top_right = 16
	s.corner_radius_bottom_left = 16
	s.corner_radius_bottom_right = 4
	s.content_margin_left = 10
	s.content_margin_right = 10
	return s

func armar_config():
	var caja = VBoxContainer.new()
	caja.add_theme_constant_override("separation", 18)
	var panel = PanelContainer.new()
	var estilo = tarjeta(Color(FONDO, 0.92), Color(SANGRE, 0.7))
	estilo.content_margin_left = 28
	estilo.content_margin_right = 28
	estilo.content_margin_top = 22
	estilo.content_margin_bottom = 26
	panel.add_theme_stylebox_override("panel", estilo)
	panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	caja.add_child(panel)
	var dentro = VBoxContainer.new()
	dentro.add_theme_constant_override("separation", 10)
	panel.add_child(dentro)
	dentro.add_child(etiqueta("CONFIGURACIÓN", GRUESA, 34, HUESO))
	dentro.add_child(etiqueta("En desarrollo", TITULO, 46, SANGRE))
	var texto = etiqueta("Esta sección aún está en desarrollo.\nPronto podrás ajustar el sonido, la pantalla y los controles.", NORMAL, 22, HUESO)
	texto.modulate.a = 0.8
	dentro.add_child(texto)
	boton_menu(caja, "VOLVER", volver)
	return caja

# Tabla de controles: acción | tecla principal | alternativa. Clic en una tecla y
# pulsar la nueva. Abajo, la pausa (fija) y restablecer.
func armar_controles():
	var caja = VBoxContainer.new()
	caja.add_theme_constant_override("separation", 8)
	caja.add_child(etiqueta("CONTROLES", GRUESA, 30, HUESO))
	var panel = PanelContainer.new()
	var estilo = tarjeta(Color(FONDO, 0.9), Color(SANGRE, 0.6))
	estilo.content_margin_left = 22
	estilo.content_margin_right = 22
	estilo.content_margin_top = 10
	estilo.content_margin_bottom = 12
	panel.add_theme_stylebox_override("panel", estilo)
	panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	caja.add_child(panel)
	var tabla = GridContainer.new()
	tabla.columns = 3
	tabla.add_theme_constant_override("h_separation", 14)
	tabla.add_theme_constant_override("v_separation", 4)
	panel.add_child(tabla)
	for texto in ["ACCIÓN", "PRINCIPAL", "ALTERNATIVA"]:
		var c = etiqueta(texto, NORMAL, 16, HUESO)
		c.modulate.a = 0.55
		tabla.add_child(c)
	for par in Controles.ACCIONES:
		var nombre = etiqueta(par[1], NORMAL, 20, HUESO)
		nombre.custom_minimum_size.x = 230
		tabla.add_child(nombre)
		for i in 2:
			var b = boton_tecla(par[0], i)
			tabla.add_child(b)
			botones_tecla.append(b)
	tabla.add_child(etiqueta("Pausa / volver", NORMAL, 20, Color(HUESO, 0.6)))
	var fija = etiqueta("ESC (fija)", GRUESA, 20, Color(HUESO, 0.6))
	fija.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tabla.add_child(fija)
	tabla.add_child(Control.new())
	nota_controles = etiqueta("Haz clic en una tecla y pulsa la nueva. ESC cancela.", NORMAL, 18, HUESO)
	nota_controles.modulate.a = 0.7
	caja.add_child(nota_controles)
	var fila = HBoxContainer.new()
	fila.add_theme_constant_override("separation", 12)
	caja.add_child(fila)
	boton_menu(fila, "VOLVER", volver)
	boton_menu(fila, "RESTABLECER", restablecer_controles)
	for b in fila.get_children():
		b.custom_minimum_size.x = 260
	return caja

func boton_tecla(accion, indice):
	var b = Button.new()
	b.custom_minimum_size = Vector2(170, 34)
	b.add_theme_font_override("font", GRUESA)
	b.add_theme_font_size_override("font_size", 19)
	b.add_theme_color_override("font_color", HUESO)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_focus_color", Color.WHITE)
	var normal = tarjeta(Color(0.16, 0.17, 0.19, 0.95), Color(HUESO, 0.25))
	normal.border_width_bottom = 4
	var encima = tarjeta(Color(SANGRE_OSCURA, 0.95), HUESO)
	encima.border_width_bottom = 4
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", encima)
	b.add_theme_stylebox_override("focus", encima)
	b.add_theme_stylebox_override("pressed", encima)
	b.add_theme_stylebox_override("hover_pressed", encima)
	b.set_meta("accion", accion)
	b.set_meta("indice", indice)
	b.pressed.connect(esperar_tecla.bind(b))
	b.mouse_entered.connect(b.grab_focus)
	b.focus_entered.connect(sonar)
	return b

func esperar_tecla(b):
	if esperando != null:
		return
	esperando = b
	esperando_accion = b.get_meta("accion")
	esperando_indice = b.get_meta("indice")
	b.text = "pulsa una tecla…"
	nota_controles.text = "Pulsa la tecla nueva para «%s». ESC cancela." % nombre_accion(esperando_accion)

func nombre_accion(accion):
	for par in Controles.ACCIONES:
		if par[0] == accion:
			return par[1]
	return accion

func refrescar_teclas():
	for b in botones_tecla:
		var t = Controles.teclas_de(b.get_meta("accion"))[b.get_meta("indice")]
		b.text = Controles.nombre_tecla(t)

func restablecer_controles():
	Controles.restablecer()
	refrescar_teclas()
	nota_controles.text = "Controles de fábrica restablecidos."

func abrir_controles():
	refrescar_teclas()
	nota_controles.text = "Haz clic en una tecla y pulsa la nueva. ESC cancela."
	mostrar(panel_controles)

# ------------------------------------------------------------------ acciones

# Muestra una de las tres vistas (menú, pisos, configuración) y le da el foco.
func mostrar(vista_nueva):
	for v in [columna, panel_pisos, panel_config, panel_controles]:
		if v != null:
			v.visible = v == vista_nueva
	# En las secciones el título se achica: deja sitio (la pantalla base es 1152x648).
	var principal = vista_nueva == columna
	titulo.add_theme_font_size_override("font_size", 108 if principal else 62)
	lema.visible = principal
	hueco.custom_minimum_size.y = 24 if principal else 8
	pie.visible = vista_nueva != panel_controles
	if vista_nueva == null:
		return
	vista_nueva.modulate.a = 0.0
	vista_nueva.position.x = -24.0
	var tw = create_tween().set_parallel()
	tw.tween_property(vista_nueva, "modulate:a", 1.0, 0.25)
	tw.tween_property(vista_nueva, "position:x", 0.0, 0.25).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var primero = primer_boton(vista_nueva)
	if primero != null:
		primero.grab_focus.call_deferred()

func primer_boton(nodo):
	for h in nodo.find_children("*", "Button", true, false):
		return h
	return null

func volver():
	mostrar(columna)

func abrir_pisos():
	mostrar(panel_pisos)

func abrir_config():
	mostrar(panel_config)

# Empieza una run nueva en el piso elegido: el zombi muerde y todo se funde a negro.
func jugar(piso):
	if empezando:
		return
	empezando = true
	Partida.nueva_run()
	Partida.zona = piso
	Puntuacion.total = 0
	Puntuacion.devorados = 0
	Puntuacion.gastado = 0
	var anim = modelo.get_node_or_null("AnimationPlayer")
	if anim != null and anim.has_animation("attack-melee-right"):
		anim.play("attack-melee-right", 0.1)
	Sonidos.tocar("mordisco")
	var tw = create_tween()
	tw.tween_property(cortina, "color", Color(0.35, 0.0, 0.02, 0.6), 0.15)
	tw.tween_property(cortina, "color", Color(0, 0, 0, 1), 0.7)
	tw.tween_callback(func(): get_tree().change_scene_to_file(PARTIDA))

func salir():
	var tw = create_tween()
	tw.tween_property(cortina, "color:a", 1.0, 0.4)
	tw.tween_callback(get_tree().quit)
